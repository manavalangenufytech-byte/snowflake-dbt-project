{{
    config(
        materialized = 'view',
        alias        = 'GOLD_SALES_SUMMARY'
    )
}}


-- ── GOLD: SALES SUMMARY ───────────────────────────────────────
-- COMBINES: SILVER_ORDERS + SILVER_ORDER_ITEMS + SILVER_PAYMENTS
-- PURPOSE:  COMPLETE SALES PICTURE PER ORDER
-- ─────────────────────────────────────────────────────────────

WITH ORDERS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_ORDERS') }}
    WHERE ORDER_STATUS != 'UNKNOWN'
      AND TOTAL_AMOUNT IS NOT NULL
),

ORDER_ITEMS AS (
    SELECT
        ORDER_ID,
        COUNT(ORDER_ITEM_ID)        AS TOTAL_ITEMS,
        SUM(QUANTITY)               AS TOTAL_QUANTITY,
        SUM(LINE_TOTAL)             AS ITEMS_TOTAL,
        SUM(DISCOUNT_AMOUNT)        AS TOTAL_ITEM_DISCOUNT
    FROM {{ source('SILVER', 'SILVER_ORDER_ITEMS') }}
    WHERE LINE_TOTAL IS NOT NULL
    GROUP BY ORDER_ID
),

PAYMENTS AS (
    SELECT
        ORDER_ID,
        MAX(PAYMENT_STATUS)         AS PAYMENT_STATUS,
        MAX(PAYMENT_METHOD)         AS PAYMENT_METHOD,
        MAX(PAYMENT_GATEWAY)        AS PAYMENT_GATEWAY,
        SUM(AMOUNT)                 AS AMOUNT_PAID,
        SUM(REFUND_AMOUNT)          AS TOTAL_REFUNDED
    FROM {{ source('SILVER', 'SILVER_PAYMENTS') }}
    WHERE PAYMENT_STATUS != 'UNKNOWN'
    GROUP BY ORDER_ID
)

SELECT

    -- ── ORDER DETAILS ────────────────────────────────────────
    O.ORDER_ID,
    O.CUSTOMER_ID,
    O.ORDER_DATE,
    O.ORDER_STATUS,

    -- ── SHIPPING DETAILS ─────────────────────────────────────
    O.SHIPPING_METHOD,
    O.SHIPPING_COST,
    O.SHIPPING_CITY,
    O.SHIPPING_STATE,
    O.SHIPPING_COUNTRY,

    -- ── ORDER ITEMS AGGREGATES ───────────────────────────────
    OI.TOTAL_ITEMS,
    OI.TOTAL_QUANTITY,
    OI.ITEMS_TOTAL,
    OI.TOTAL_ITEM_DISCOUNT,

    -- ── FINANCIALS ───────────────────────────────────────────
    O.DISCOUNT_AMOUNT                               AS ORDER_DISCOUNT,
    O.TAX_AMOUNT,
    O.SHIPPING_COST                                 AS SHIPPING_CHARGES,
    O.TOTAL_AMOUNT                                  AS ORDER_TOTAL,

    -- ── PAYMENT DETAILS ──────────────────────────────────────
    P.PAYMENT_STATUS,
    P.PAYMENT_METHOD,
    P.PAYMENT_GATEWAY,
    P.AMOUNT_PAID,
    P.TOTAL_REFUNDED,

    -- ── DERIVED METRICS ──────────────────────────────────────
    CASE
        WHEN P.AMOUNT_PAID IS NOT NULL AND O.TOTAL_AMOUNT > 0
        THEN ROUND((P.AMOUNT_PAID / O.TOTAL_AMOUNT) * 100, 2)
        ELSE NULL
    END                                             AS PAYMENT_COMPLETION_PCT,

    CASE
        WHEN P.TOTAL_REFUNDED IS NOT NULL AND P.AMOUNT_PAID > 0
        THEN ROUND((P.TOTAL_REFUNDED / P.AMOUNT_PAID) * 100, 2)
        ELSE 0
    END                                             AS REFUND_PCT,

    -- ── ORDER FLAG ───────────────────────────────────────────
    CASE
        WHEN O.ORDER_STATUS = 'DELIVERED'
         AND P.PAYMENT_STATUS = 'SUCCESS'  THEN 'COMPLETED'
        WHEN O.ORDER_STATUS = 'CANCELLED'  THEN 'CANCELLED'
        WHEN P.PAYMENT_STATUS = 'FAILED'   THEN 'PAYMENT_FAILED'
        WHEN P.PAYMENT_STATUS = 'REFUNDED' THEN 'REFUNDED'
        ELSE 'IN_PROGRESS'
    END                                             AS ORDER_FLAG,

    -- ── AUDIT ────────────────────────────────────────────────
    CURRENT_TIMESTAMP()                             AS GOLD_LOAD_TIMESTAMP

FROM ORDERS              O
LEFT JOIN ORDER_ITEMS    OI ON O.ORDER_ID   = OI.ORDER_ID
LEFT JOIN PAYMENTS       P  ON O.ORDER_ID   = P.ORDER_ID
