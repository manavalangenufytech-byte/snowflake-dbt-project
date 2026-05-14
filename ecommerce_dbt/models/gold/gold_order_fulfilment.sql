{{
    config(
        materialized = 'view',
        alias        = 'GOLD_ORDER_FULFILMENT'
    )
}}


-- ── GOLD: ORDER FULFILMENT ────────────────────────────────────
-- COMBINES: ORDERS + ORDER_ITEMS + CUSTOMERS + PRODUCTS
-- PURPOSE:  END TO END ORDER FULFILMENT AND DELIVERY ANALYTICS
-- ─────────────────────────────────────────────────────────────

WITH ORDERS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_ORDERS') }}
    WHERE ORDER_STATUS != 'UNKNOWN'
),

ORDER_ITEMS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_ORDER_ITEMS') }}
),

CUSTOMERS AS (
    SELECT
        CUSTOMER_ID,
        FULL_NAME,
        CUSTOMER_SEGMENT,
        EMAIL,
        CITY          AS CUSTOMER_CITY,
        STATE         AS CUSTOMER_STATE
    FROM {{ source('SILVER', 'SILVER_CUSTOMERS') }}
),

PRODUCTS AS (
    SELECT
        PRODUCT_ID,
        PRODUCT_NAME,
        CATEGORY,
        BRAND
    FROM {{ source('SILVER', 'SILVER_PRODUCTS') }}
)

SELECT

    -- ── ORDER HEADER ─────────────────────────────────────────
    O.ORDER_ID,
    O.ORDER_DATE,
    O.ORDER_STATUS,

    -- ── CUSTOMER DETAILS ─────────────────────────────────────
    C.CUSTOMER_ID,
    C.FULL_NAME                                     AS CUSTOMER_NAME,
    C.CUSTOMER_SEGMENT,
    C.EMAIL,
    C.CUSTOMER_CITY,
    C.CUSTOMER_STATE,

    -- ── ORDER ITEM DETAILS ───────────────────────────────────
    OI.ORDER_ITEM_ID,
    OI.QUANTITY,
    OI.UNIT_PRICE,
    OI.DISCOUNT_AMOUNT,
    OI.LINE_TOTAL,
    OI.RETURN_STATUS,
    OI.RETURN_DATE,

    -- ── PRODUCT DETAILS ──────────────────────────────────────
    P.PRODUCT_ID,
    P.PRODUCT_NAME,
    P.CATEGORY,
    P.BRAND,

    -- ── SHIPPING DETAILS ─────────────────────────────────────
    O.SHIPPING_METHOD,
    O.SHIPPING_CITY,
    O.SHIPPING_STATE,
    O.SHIPPING_COUNTRY,
    O.SHIPPING_COST,

    -- ── FINANCIALS ───────────────────────────────────────────
    O.TOTAL_AMOUNT,
    O.TAX_AMOUNT,
    O.DISCOUNT_AMOUNT                               AS ORDER_DISCOUNT,

    -- ── DERIVED METRICS ──────────────────────────────────────
    -- IS CUSTOMER CITY SAME AS SHIPPING CITY
    CASE
        WHEN UPPER(TRIM(C.CUSTOMER_CITY)) = UPPER(TRIM(O.SHIPPING_CITY))
        THEN 'LOCAL'
        ELSE 'OUTSTATION'
    END                                             AS DELIVERY_TYPE,

    -- RETURN FLAG
    CASE
        WHEN OI.RETURN_STATUS IN ('RETURNED', 'PARTIAL_RETURN') THEN 'YES'
        ELSE 'NO'
    END                                             AS IS_RETURNED,

    -- ORDER COMPLETION FLAG
    CASE
        WHEN O.ORDER_STATUS = 'DELIVERED'
         AND OI.RETURN_STATUS = 'NOT_RETURNED' THEN 'FULLY_COMPLETED'
        WHEN O.ORDER_STATUS = 'DELIVERED'
         AND OI.RETURN_STATUS = 'PARTIAL_RETURN' THEN 'PARTIALLY_RETURNED'
        WHEN O.ORDER_STATUS = 'DELIVERED'
         AND OI.RETURN_STATUS = 'RETURNED' THEN 'FULLY_RETURNED'
        WHEN O.ORDER_STATUS = 'CANCELLED' THEN 'CANCELLED'
        ELSE 'IN_PROGRESS'
    END                                             AS FULFILMENT_STATUS,

    -- ── AUDIT ────────────────────────────────────────────────
    CURRENT_TIMESTAMP()                             AS GOLD_LOAD_TIMESTAMP

FROM ORDERS                 O
LEFT JOIN ORDER_ITEMS       OI ON O.ORDER_ID    = OI.ORDER_ID
LEFT JOIN CUSTOMERS         C  ON O.CUSTOMER_ID = C.CUSTOMER_ID
LEFT JOIN PRODUCTS          P  ON OI.PRODUCT_ID = P.PRODUCT_ID