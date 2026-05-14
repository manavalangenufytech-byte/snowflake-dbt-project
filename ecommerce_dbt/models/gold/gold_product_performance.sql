{{
    config(
        materialized = 'view',
        alias        = 'GOLD_PRODUCT_PERFORMANCE'
    )
}}


-- ── GOLD: PRODUCT PERFORMANCE ─────────────────────────────────
-- COMBINES: SILVER_PRODUCTS + SILVER_ORDER_ITEMS + SILVER_ORDERS
-- PURPOSE:  PRODUCT SALES, RETURNS AND REVENUE ANALYTICS
-- ─────────────────────────────────────────────────────────────

WITH PRODUCTS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_PRODUCTS') }}
),

ORDER_ITEMS AS (
    SELECT
        OI.PRODUCT_ID,
        COUNT(OI.ORDER_ITEM_ID)                         AS TOTAL_ORDERS,
        SUM(OI.QUANTITY)                                AS TOTAL_QUANTITY_SOLD,
        SUM(OI.LINE_TOTAL)                              AS TOTAL_REVENUE,
        AVG(OI.UNIT_PRICE)                              AS AVG_SELLING_PRICE,
        SUM(OI.DISCOUNT_AMOUNT)                         AS TOTAL_DISCOUNTS_GIVEN,
        COUNT(CASE WHEN OI.RETURN_STATUS
              IN ('RETURNED', 'PARTIAL_RETURN')
              THEN 1 END)                               AS TOTAL_RETURNS,
        COUNT(CASE WHEN O.ORDER_STATUS = 'DELIVERED'
              THEN 1 END)                               AS DELIVERED_COUNT,
        COUNT(CASE WHEN O.ORDER_STATUS = 'CANCELLED'
              THEN 1 END)                               AS CANCELLED_COUNT
    FROM {{ source('SILVER', 'SILVER_ORDER_ITEMS') }}  OI
    LEFT JOIN {{ source('SILVER', 'SILVER_ORDERS') }}  O
           ON OI.ORDER_ID = O.ORDER_ID
    WHERE OI.LINE_TOTAL IS NOT NULL
    GROUP BY OI.PRODUCT_ID
)

SELECT

    -- ── PRODUCT DETAILS ──────────────────────────────────────
    P.PRODUCT_ID,
    P.PRODUCT_NAME,
    P.CATEGORY,
    P.SUB_CATEGORY,
    P.BRAND,
    P.SKU,
    P.UNIT_PRICE                                    AS CATALOGUE_PRICE,
    P.COST_PRICE,
    P.MARGIN_PCT                                    AS CATALOGUE_MARGIN_PCT,
    P.STOCK_QUANTITY                                AS CURRENT_STOCK,
    P.IS_ACTIVE,

    -- ── SALES METRICS ────────────────────────────────────────
    COALESCE(OI.TOTAL_ORDERS, 0)                    AS TOTAL_ORDERS,
    COALESCE(OI.TOTAL_QUANTITY_SOLD, 0)             AS TOTAL_QUANTITY_SOLD,
    COALESCE(OI.TOTAL_REVENUE, 0)                   AS TOTAL_REVENUE,
    COALESCE(OI.AVG_SELLING_PRICE, 0)               AS AVG_SELLING_PRICE,
    COALESCE(OI.TOTAL_DISCOUNTS_GIVEN, 0)           AS TOTAL_DISCOUNTS_GIVEN,

    -- ── RETURN METRICS ───────────────────────────────────────
    COALESCE(OI.TOTAL_RETURNS, 0)                   AS TOTAL_RETURNS,
    CASE
        WHEN COALESCE(OI.TOTAL_ORDERS, 0) > 0
        THEN ROUND(COALESCE(OI.TOTAL_RETURNS, 0) * 100.0 / OI.TOTAL_ORDERS, 2)
        ELSE 0
    END                                             AS RETURN_RATE_PCT,

    -- ── DELIVERY METRICS ─────────────────────────────────────
    COALESCE(OI.DELIVERED_COUNT, 0)                 AS DELIVERED_COUNT,
    COALESCE(OI.CANCELLED_COUNT, 0)                 AS CANCELLED_COUNT,

    -- ── DERIVED REVENUE METRICS ──────────────────────────────
    -- NET REVENUE AFTER DISCOUNTS
    COALESCE(OI.TOTAL_REVENUE, 0)
    - COALESCE(OI.TOTAL_DISCOUNTS_GIVEN, 0)         AS NET_REVENUE,

    -- GROSS PROFIT
    CASE
        WHEN P.COST_PRICE IS NOT NULL
        THEN COALESCE(OI.TOTAL_REVENUE, 0)
           - (P.COST_PRICE * COALESCE(OI.TOTAL_QUANTITY_SOLD, 0))
        ELSE NULL
    END                                             AS GROSS_PROFIT,

    -- PRICE VARIANCE (CATALOGUE VS ACTUAL SELLING)
    CASE
        WHEN P.UNIT_PRICE IS NOT NULL
         AND COALESCE(OI.AVG_SELLING_PRICE, 0) > 0
        THEN ROUND(OI.AVG_SELLING_PRICE - P.UNIT_PRICE, 2)
        ELSE NULL
    END                                             AS PRICE_VARIANCE,

    -- ── PRODUCT PERFORMANCE TIER ─────────────────────────────
    CASE
        WHEN COALESCE(OI.TOTAL_REVENUE, 0) >= 500000 THEN 'TOP_SELLER'
        WHEN COALESCE(OI.TOTAL_REVENUE, 0) >= 100000 THEN 'GOOD_SELLER'
        WHEN COALESCE(OI.TOTAL_REVENUE, 0) >= 10000  THEN 'AVERAGE_SELLER'
        WHEN COALESCE(OI.TOTAL_REVENUE, 0) > 0       THEN 'LOW_SELLER'
        ELSE 'NO_SALES'
    END                                             AS PERFORMANCE_TIER,

    -- ── AUDIT ────────────────────────────────────────────────
    CURRENT_TIMESTAMP()                             AS GOLD_LOAD_TIMESTAMP

FROM PRODUCTS               P
LEFT JOIN ORDER_ITEMS       OI ON P.PRODUCT_ID = OI.PRODUCT_ID