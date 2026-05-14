{{
    config(
        materialized = 'table',
        alias        = 'SILVER_PAYMENTS'
    )
}}

SELECT

    -- ── PRIMARY KEYS ─────────────────────────────────────────
    PAYMENT_ID,
    ORDER_ID,
    CUSTOMER_ID,

    -- ── PAYMENT METHOD STANDARDISATION ───────────────────────
    CASE
        WHEN UPPER(TRIM(PAYMENT_METHOD)) IN ('CREDIT CARD', 'CREDITCARD') THEN 'CREDIT_CARD'
        WHEN UPPER(TRIM(PAYMENT_METHOD)) = 'UPI'                          THEN 'UPI'
        WHEN UPPER(TRIM(PAYMENT_METHOD)) = 'NET BANKING'                  THEN 'NET_BANKING'
        WHEN UPPER(TRIM(PAYMENT_METHOD)) = 'COD'                          THEN 'COD'
        ELSE 'UNKNOWN'
    END                                         AS PAYMENT_METHOD,

    -- ── GATEWAY STANDARDISATION ──────────────────────────────
    CASE
        WHEN UPPER(TRIM(PAYMENT_GATEWAY)) = 'RAZORPAY' THEN 'RAZORPAY'
        WHEN UPPER(TRIM(PAYMENT_GATEWAY)) = 'STRIPE'   THEN 'STRIPE'
        WHEN UPPER(TRIM(PAYMENT_GATEWAY)) = 'PAYPAL'   THEN 'PAYPAL'
        ELSE 'UNKNOWN'
    END                                         AS PAYMENT_GATEWAY,

    NULLIF(TRIM(GATEWAY_TXN_ID), '')            AS GATEWAY_TXN_ID,

    -- ── PAYMENT STATUS STANDARDISATION ───────────────────────
    CASE
        WHEN UPPER(TRIM(PAYMENT_STATUS)) = 'SUCCESS'  THEN 'SUCCESS'
        WHEN UPPER(TRIM(PAYMENT_STATUS)) = 'FAILED'   THEN 'FAILED'
        WHEN UPPER(TRIM(PAYMENT_STATUS)) = 'PENDING'  THEN 'PENDING'
        WHEN UPPER(TRIM(PAYMENT_STATUS)) = 'REFUNDED' THEN 'REFUNDED'
        ELSE 'UNKNOWN'
    END                                         AS PAYMENT_STATUS,

    -- ── PAYMENT DATE CLEANING ────────────────────────────────
    CASE
        WHEN TRY_TO_DATE(PAYMENT_DATE, 'YYYY-MM-DD')  IS NOT NULL THEN TRY_TO_DATE(PAYMENT_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(PAYMENT_DATE, 'DD/MM/YYYY')  IS NOT NULL THEN TRY_TO_DATE(PAYMENT_DATE, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(PAYMENT_DATE, 'MM-DD-YYYY')  IS NOT NULL THEN TRY_TO_DATE(PAYMENT_DATE, 'MM-DD-YYYY')
        ELSE NULL
    END                                         AS PAYMENT_DATE,

    -- ── AMOUNT CLEANING ──────────────────────────────────────
    -- REMOVE CURRENCY SYMBOLS, REJECT NEGATIVES AND ZERO
    CASE
        WHEN AMOUNT IS NULL OR TRIM(AMOUNT) = ''                                              THEN NULL
        WHEN TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(AMOUNT), '[₹$A-Za-z ]', ''), 18, 2) <= 0    THEN NULL
        ELSE TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(AMOUNT), '[₹$A-Za-z ]', ''), 18, 2)
    END                                         AS AMOUNT,

    -- ── CURRENCY STANDARDISATION ─────────────────────────────
    CASE
        WHEN UPPER(TRIM(CURRENCY_CODE)) IN ('INR', 'RUPEE') THEN 'INR'
        WHEN UPPER(TRIM(CURRENCY_CODE)) = 'USD'             THEN 'USD'
        ELSE 'UNKNOWN'
    END                                         AS CURRENCY_CODE,

    -- ── FAILURE REASON CLEANING ───────────────────────────────
    NULLIF(TRIM(FAILURE_REASON), '')            AS FAILURE_REASON,

    -- ── REFUND AMOUNT CLEANING ────────────────────────────────
    -- REJECT NEGATIVE REFUNDS
    CASE
        WHEN REFUND_AMOUNT IS NULL OR TRIM(REFUND_AMOUNT) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(TRIM(REFUND_AMOUNT), 18, 2) < 0    THEN NULL
        ELSE TRY_TO_DECIMAL(TRIM(REFUND_AMOUNT), 18, 2)
    END                                         AS REFUND_AMOUNT,

    -- ── REFUND DATE CLEANING ─────────────────────────────────
    CASE
        WHEN TRY_TO_DATE(REFUND_DATE, 'YYYY-MM-DD') IS NOT NULL THEN TRY_TO_DATE(REFUND_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(REFUND_DATE, 'DD/MM/YYYY') IS NOT NULL THEN TRY_TO_DATE(REFUND_DATE, 'DD/MM/YYYY')
        ELSE NULL
    END                                         AS REFUND_DATE,

    TRY_TO_DATE(CREATED_AT, 'YYYY-MM-DD')       AS CREATED_AT,

    -- ── AUDIT COLUMNS ────────────────────────────────────────
    SRC_FILE_NAME,
    RAW_LOAD_TIMESTAMP,
    RAW_BATCH_ID,
    CURRENT_TIMESTAMP()                         AS SILVER_LOAD_TIMESTAMP

FROM {{ source('BRONZE', 'BRONZE_PAYMENTS') }}
