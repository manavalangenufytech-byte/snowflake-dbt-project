{{
    config(
        materialized = 'view',
        alias        = 'GOLD_CUSTOMER_ORDERS'
    )
}}


-- ── GOLD: CUSTOMER 360 ────────────────────────────────────────
-- COMBINES: SILVER_CUSTOMERS + SILVER_ORDERS + SILVER_PAYMENTS
-- PURPOSE:  COMPLETE CUSTOMER BEHAVIOUR AND ORDER HISTORY
-- ─────────────────────────────────────────────────────────────

WITH CUSTOMERS AS (
    SELECT * FROM {{ source('SILVER', 'SILVER_CUSTOMERS') }}
),

ORDERS AS (
    SELECT
        CUSTOMER_ID,
        COUNT(ORDER_ID)                             AS TOTAL_ORDERS,
        SUM(TOTAL_AMOUNT)                           AS TOTAL_ORDER_VALUE,
        AVG(TOTAL_AMOUNT)                           AS AVG_ORDER_VALUE,
        MIN(ORDER_DATE)                             AS FIRST_ORDER_DATE,
        MAX(ORDER_DATE)                             AS LAST_ORDER_DATE,
        COUNT(CASE WHEN ORDER_STATUS = 'DELIVERED'  THEN 1 END) AS DELIVERED_ORDERS,
        COUNT(CASE WHEN ORDER_STATUS = 'CANCELLED'  THEN 1 END) AS CANCELLED_ORDERS,
        COUNT(CASE WHEN ORDER_STATUS = 'PENDING'    THEN 1 END) AS PENDING_ORDERS
    FROM {{ source('SILVER', 'SILVER_ORDERS') }}
    WHERE ORDER_STATUS != 'UNKNOWN'
    GROUP BY CUSTOMER_ID
),

PAYMENTS AS (
    SELECT
        CUSTOMER_ID,
        COUNT(PAYMENT_ID)                           AS TOTAL_PAYMENTS,
        SUM(AMOUNT)                                 AS TOTAL_AMOUNT_PAID,
        SUM(REFUND_AMOUNT)                          AS TOTAL_REFUNDED,
        COUNT(CASE WHEN PAYMENT_STATUS = 'SUCCESS'  THEN 1 END) AS SUCCESSFUL_PAYMENTS,
        COUNT(CASE WHEN PAYMENT_STATUS = 'FAILED'   THEN 1 END) AS FAILED_PAYMENTS,
        MAX(PAYMENT_METHOD)                         AS PREFERRED_PAYMENT_METHOD
    FROM {{ source('SILVER', 'SILVER_PAYMENTS') }}
    WHERE PAYMENT_STATUS != 'UNKNOWN'
    GROUP BY CUSTOMER_ID
)

SELECT

    -- ── CUSTOMER PROFILE ─────────────────────────────────────
    C.CUSTOMER_ID,
    C.FULL_NAME,
    C.EMAIL,
    C.PHONE,
    C.GENDER,
    C.AGE,
    C.CITY,
    C.STATE,
    C.COUNTRY,
    C.CUSTOMER_SEGMENT,
    C.IS_ACTIVE,
    C.REGISTRATION_DATE,

    -- ── ORDER METRICS ────────────────────────────────────────
    COALESCE(O.TOTAL_ORDERS, 0)                     AS TOTAL_ORDERS,
    COALESCE(O.TOTAL_ORDER_VALUE, 0)                AS TOTAL_ORDER_VALUE,
    COALESCE(O.AVG_ORDER_VALUE, 0)                  AS AVG_ORDER_VALUE,
    O.FIRST_ORDER_DATE,
    O.LAST_ORDER_DATE,
    COALESCE(O.DELIVERED_ORDERS, 0)                 AS DELIVERED_ORDERS,
    COALESCE(O.CANCELLED_ORDERS, 0)                 AS CANCELLED_ORDERS,
    COALESCE(O.PENDING_ORDERS, 0)                   AS PENDING_ORDERS,

    -- ── PAYMENT METRICS ──────────────────────────────────────
    COALESCE(P.TOTAL_AMOUNT_PAID, 0)                AS TOTAL_AMOUNT_PAID,
    COALESCE(P.TOTAL_REFUNDED, 0)                   AS TOTAL_REFUNDED,
    COALESCE(P.SUCCESSFUL_PAYMENTS, 0)              AS SUCCESSFUL_PAYMENTS,
    COALESCE(P.FAILED_PAYMENTS, 0)                  AS FAILED_PAYMENTS,
    P.PREFERRED_PAYMENT_METHOD,

    -- ── DERIVED METRICS ──────────────────────────────────────
    -- DAYS SINCE LAST ORDER
    CASE
        WHEN O.LAST_ORDER_DATE IS NOT NULL
        THEN DATEDIFF(DAY, O.LAST_ORDER_DATE, CURRENT_DATE())
        ELSE NULL
    END                                             AS DAYS_SINCE_LAST_ORDER,

    -- CUSTOMER LIFETIME VALUE
    COALESCE(O.TOTAL_ORDER_VALUE, 0)
    - COALESCE(P.TOTAL_REFUNDED, 0)                 AS CUSTOMER_LIFETIME_VALUE,

    -- CANCELLATION RATE
    CASE
        WHEN COALESCE(O.TOTAL_ORDERS, 0) > 0
        THEN ROUND(COALESCE(O.CANCELLED_ORDERS, 0) * 100.0 / O.TOTAL_ORDERS, 2)
        ELSE 0
    END                                             AS CANCELLATION_RATE_PCT,

    -- PAYMENT FAILURE RATE
    CASE
        WHEN COALESCE(P.TOTAL_PAYMENTS, 0) > 0
        THEN ROUND(COALESCE(P.FAILED_PAYMENTS, 0) * 100.0 / P.TOTAL_PAYMENTS, 2)
        ELSE 0
    END                                             AS PAYMENT_FAILURE_RATE_PCT,

    -- ── CUSTOMER CATEGORY ────────────────────────────────────
    CASE
        WHEN COALESCE(O.TOTAL_ORDER_VALUE, 0) >= 100000 THEN 'PLATINUM'
        WHEN COALESCE(O.TOTAL_ORDER_VALUE, 0) >= 50000  THEN 'GOLD'
        WHEN COALESCE(O.TOTAL_ORDER_VALUE, 0) >= 10000  THEN 'SILVER'
        WHEN COALESCE(O.TOTAL_ORDER_VALUE, 0) > 0       THEN 'BRONZE'
        ELSE 'NO_ORDERS'
    END                                             AS CUSTOMER_VALUE_TIER,

    -- ── AUDIT ────────────────────────────────────────────────
    CURRENT_TIMESTAMP()                             AS GOLD_LOAD_TIMESTAMP

FROM CUSTOMERS              C
LEFT JOIN ORDERS            O ON C.CUSTOMER_ID = O.CUSTOMER_ID
LEFT JOIN PAYMENTS          P ON C.CUSTOMER_ID = P.CUSTOMER_ID