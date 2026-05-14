{{
    config(
        materialized = 'table',
        alias        = 'SILVER_ORDERS'
    )
}}


SELECT

    -- ── PRIMARY KEY ──────────────────────────────────────────
    ORDER_ID,
    CUSTOMER_ID,

    -- ── ORDER DATE CLEANING ──────────────────────────────────
    CASE
        WHEN TRY_TO_DATE(ORDER_DATE, 'YYYY-MM-DD')  IS NOT NULL THEN TRY_TO_DATE(ORDER_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(ORDER_DATE, 'DD/MM/YYYY')  IS NOT NULL THEN TRY_TO_DATE(ORDER_DATE, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(ORDER_DATE, 'MM-DD-YYYY')  IS NOT NULL THEN TRY_TO_DATE(ORDER_DATE, 'MM-DD-YYYY')
        WHEN TRY_TO_DATE(ORDER_DATE, 'DD-MON-YYYY') IS NOT NULL THEN TRY_TO_DATE(ORDER_DATE, 'DD-MON-YYYY')
        ELSE NULL
    END                                         AS ORDER_DATE,

    -- ── ORDER STATUS STANDARDISATION ─────────────────────────
    CASE
        WHEN UPPER(TRIM(ORDER_STATUS)) = 'PENDING'   THEN 'PENDING'
        WHEN UPPER(TRIM(ORDER_STATUS)) = 'SHIPPED'   THEN 'SHIPPED'
        WHEN UPPER(TRIM(ORDER_STATUS)) = 'DELIVERED' THEN 'DELIVERED'
        WHEN UPPER(TRIM(ORDER_STATUS)) = 'CANCELLED' THEN 'CANCELLED'
        ELSE 'UNKNOWN'
    END                                         AS ORDER_STATUS,

    -- ── SHIPPING ADDRESS CLEANING ────────────────────────────
    NULLIF(TRIM(SHIPPING_ADDRESS), '')          AS SHIPPING_ADDRESS,
    INITCAP(TRIM(SHIPPING_CITY))                AS SHIPPING_CITY,
    INITCAP(TRIM(SHIPPING_STATE))               AS SHIPPING_STATE,

    CASE
        WHEN UPPER(TRIM(SHIPPING_COUNTRY)) IN ('INDIA', 'IND', 'IN') THEN 'INDIA'
        ELSE INITCAP(TRIM(SHIPPING_COUNTRY))
    END                                         AS SHIPPING_COUNTRY,

    CASE
        WHEN SHIPPING_POSTAL IS NULL             THEN NULL
        WHEN TRIM(SHIPPING_POSTAL) = 'N/A'       THEN NULL
        WHEN LENGTH(TRIM(SHIPPING_POSTAL)) < 5   THEN NULL
        ELSE TRIM(SHIPPING_POSTAL)
    END                                         AS SHIPPING_POSTAL,

    -- ── SHIPPING METHOD STANDARDISATION ──────────────────────
    CASE
        WHEN UPPER(TRIM(SHIPPING_METHOD)) = 'STANDARD' THEN 'STANDARD'
        WHEN UPPER(TRIM(SHIPPING_METHOD)) = 'EXPRESS'  THEN 'EXPRESS'
        WHEN UPPER(TRIM(SHIPPING_METHOD)) = 'SAME-DAY' THEN 'SAME-DAY'
        ELSE 'UNKNOWN'
    END                                         AS SHIPPING_METHOD,

    -- ── AMOUNT CLEANING ──────────────────────────────────────
    -- REMOVE CURRENCY SYMBOLS, REJECT NEGATIVES
    CASE
        WHEN SHIPPING_COST IS NULL OR TRIM(SHIPPING_COST) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(SHIPPING_COST), '[₹$A-Za-z ]', ''), 18, 2) < 0 THEN NULL
        ELSE TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(SHIPPING_COST), '[₹$A-Za-z ]', ''), 18, 2)
    END                                         AS SHIPPING_COST,

    NULLIF(TRIM(DISCOUNT_CODE), '')             AS DISCOUNT_CODE,

    CASE
        WHEN DISCOUNT_AMOUNT IS NULL OR TRIM(DISCOUNT_AMOUNT) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(TRIM(DISCOUNT_AMOUNT), 18, 2) < 0      THEN NULL
        ELSE TRY_TO_DECIMAL(TRIM(DISCOUNT_AMOUNT), 18, 2)
    END                                         AS DISCOUNT_AMOUNT,

    CASE
        WHEN TAX_AMOUNT IS NULL OR TRIM(TAX_AMOUNT) = '' THEN NULL
        ELSE TRY_TO_DECIMAL(TRIM(TAX_AMOUNT), 18, 2)
    END                                         AS TAX_AMOUNT,

    -- REJECT NEGATIVE AND ZERO TOTAL AMOUNTS
    CASE
        WHEN TOTAL_AMOUNT IS NULL OR TRIM(TOTAL_AMOUNT) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(TOTAL_AMOUNT), '[₹$A-Za-z ]', ''), 18, 2) <= 0 THEN NULL
        ELSE TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(TOTAL_AMOUNT), '[₹$A-Za-z ]', ''), 18, 2)
    END                                         AS TOTAL_AMOUNT,

    -- ── CURRENCY STANDARDISATION ─────────────────────────────
    CASE
        WHEN UPPER(TRIM(CURRENCY_CODE)) IN ('INR', 'RUPEE') THEN 'INR'
        WHEN UPPER(TRIM(CURRENCY_CODE)) = 'USD'             THEN 'USD'
        ELSE 'UNKNOWN'
    END                                         AS CURRENCY_CODE,

    NULLIF(TRIM(NOTES), '')                     AS NOTES,

    -- ── DATES ────────────────────────────────────────────────
    TRY_TO_DATE(CREATED_AT,  'YYYY-MM-DD')      AS CREATED_AT,
    TRY_TO_DATE(UPDATED_AT,  'YYYY-MM-DD')      AS UPDATED_AT,

    -- ── AUDIT COLUMNS ────────────────────────────────────────
    SRC_FILE_NAME,
    RAW_LOAD_TIMESTAMP,
    RAW_BATCH_ID,
    CURRENT_TIMESTAMP()                         AS SILVER_LOAD_TIMESTAMP

FROM {{ source('BRONZE', 'BRONZE_ORDERS') }}
