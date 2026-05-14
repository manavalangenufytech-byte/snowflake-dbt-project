{{
    config(
        materialized = 'view',
        alias        = 'GOLD_PAYMENT_SUMMARY'
    )
}}


-- ── GOLD: PAYMENT SUMMARY ─────────────────────────────────────
-- COMBINES: SILVER_PAYMENTS + SILVER_ORDERS + SILVER_CUSTOMERS
-- PURPOSE:  PAYMENT METHOD, GATEWAY AND FAILURE ANALYTICS
-- ─────────────────────────────────────────────────────────────

WITH PAYMENTS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_PAYMENTS') }}
    WHERE PAYMENT_STATUS != 'UNKNOWN'
),

ORDERS AS (
    SELECT
        ORDER_ID,
        ORDER_DATE,
        ORDER_STATUS,
        TOTAL_AMOUNT
    FROM {{ source('SILVER', 'SILVER_ORDERS') }}
),

CUSTOMERS AS (
    SELECT
        CUSTOMER_ID,
        FULL_NAME,
        CUSTOMER_SEGMENT,
        CITY,
        STATE
    FROM {{ source('SILVER', 'SILVER_CUSTOMERS') }}
)

SELECT

    -- ── PAYMENT DETAILS ──────────────────────────────────────
    P.PAYMENT_ID,
    P.ORDER_ID,
    P.CUSTOMER_ID,
    P.PAYMENT_DATE,
    P.PAYMENT_METHOD,
    P.PAYMENT_GATEWAY,
    P.PAYMENT_STATUS,
    P.AMOUNT,
    P.CURRENCY_CODE,
    P.FAILURE_REASON,
    P.REFUND_AMOUNT,
    P.REFUND_DATE,

    -- ── ORDER DETAILS ────────────────────────────────────────
    O.ORDER_DATE,
    O.ORDER_STATUS,
    O.TOTAL_AMOUNT                                  AS ORDER_TOTAL,

    -- ── CUSTOMER DETAILS ─────────────────────────────────────
    C.FULL_NAME                                     AS CUSTOMER_NAME,
    C.CUSTOMER_SEGMENT,
    C.CITY,
    C.STATE,

    -- ── DERIVED METRICS ──────────────────────────────────────
    -- DAYS BETWEEN ORDER AND PAYMENT
    CASE
        WHEN O.ORDER_DATE IS NOT NULL
         AND P.PAYMENT_DATE IS NOT NULL
        THEN DATEDIFF(DAY, O.ORDER_DATE, P.PAYMENT_DATE)
        ELSE NULL
    END                                             AS DAYS_TO_PAYMENT,

    -- PAYMENT VS ORDER AMOUNT MATCH
    CASE
        WHEN O.TOTAL_AMOUNT IS NOT NULL
         AND P.AMOUNT IS NOT NULL
         AND O.TOTAL_AMOUNT = P.AMOUNT THEN 'MATCHED'
        WHEN O.TOTAL_AMOUNT IS NOT NULL
         AND P.AMOUNT IS NOT NULL
         AND O.TOTAL_AMOUNT != P.AMOUNT THEN 'MISMATCH'
        ELSE 'UNKNOWN'
    END                                             AS AMOUNT_MATCH_STATUS,

    -- REFUND FLAG
    CASE
        WHEN P.REFUND_AMOUNT IS NOT NULL
         AND P.REFUND_AMOUNT > 0        THEN 'YES'
        ELSE 'NO'
    END                                             AS IS_REFUNDED,

    -- FULL REFUND VS PARTIAL REFUND
    CASE
        WHEN P.REFUND_AMOUNT IS NULL            THEN 'NO_REFUND'
        WHEN P.REFUND_AMOUNT >= P.AMOUNT        THEN 'FULL_REFUND'
        WHEN P.REFUND_AMOUNT < P.AMOUNT         THEN 'PARTIAL_REFUND'
        ELSE 'NO_REFUND'
    END                                             AS REFUND_TYPE,

    -- ── AUDIT ────────────────────────────────────────────────
    CURRENT_TIMESTAMP()                             AS GOLD_LOAD_TIMESTAMP

FROM PAYMENTS               P
LEFT JOIN ORDERS            O ON P.ORDER_ID    = O.ORDER_ID
LEFT JOIN CUSTOMERS         C ON P.CUSTOMER_ID = C.CUSTOMER_ID
