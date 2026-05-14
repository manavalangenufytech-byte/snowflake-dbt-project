{{
    config(
        materialized = 'table',
        alias        = 'SILVER_ORDER_ITEMS'
    )
}}

SELECT

    -- ── PRIMARY KEYS ─────────────────────────────────────────
    ORDER_ITEM_ID,
    ORDER_ID,
    PRODUCT_ID,

    -- ── QUANTITY CLEANING ────────────────────────────────────
    -- REJECT NEGATIVE, ZERO, AND DECIMAL QUANTITIES
    CASE
        WHEN QUANTITY IS NULL                            THEN NULL
        WHEN TRY_TO_NUMBER(TRIM(QUANTITY)) IS NULL       THEN NULL
        WHEN TRY_TO_NUMBER(TRIM(QUANTITY)) <= 0          THEN NULL
        WHEN TRIM(QUANTITY) LIKE '%.%'                   THEN NULL
        ELSE TRY_TO_NUMBER(TRIM(QUANTITY))
    END                                         AS QUANTITY,

    -- ── PRICE CLEANING ───────────────────────────────────────
    CASE
        WHEN UNIT_PRICE IS NULL OR TRIM(UNIT_PRICE) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2) < 0 THEN NULL
        ELSE TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2)
    END                                         AS UNIT_PRICE,

    CASE
        WHEN DISCOUNT_AMOUNT IS NULL OR TRIM(DISCOUNT_AMOUNT) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(TRIM(DISCOUNT_AMOUNT), 18, 2) < 0      THEN 0
        ELSE TRY_TO_DECIMAL(TRIM(DISCOUNT_AMOUNT), 18, 2)
    END                                         AS DISCOUNT_AMOUNT,

    CASE
        WHEN LINE_TOTAL IS NULL OR TRIM(LINE_TOTAL) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(TRIM(LINE_TOTAL), 18, 2) <= 0           THEN NULL
        ELSE TRY_TO_DECIMAL(TRIM(LINE_TOTAL), 18, 2)
    END                                         AS LINE_TOTAL,

    -- ── RETURN STATUS STANDARDISATION ────────────────────────
    CASE
        WHEN RETURN_STATUS IS NULL OR TRIM(RETURN_STATUS) = ''        THEN 'NOT_RETURNED'
        WHEN UPPER(TRIM(RETURN_STATUS)) = 'RETURNED'                   THEN 'RETURNED'
        WHEN UPPER(TRIM(RETURN_STATUS)) IN ('PARTIAL_RETURN',
                                            'PARTIAL RETURN')          THEN 'PARTIAL_RETURN'
        ELSE 'UNKNOWN'
    END                                         AS RETURN_STATUS,

    -- ── RETURN DATE CLEANING ─────────────────────────────────
    CASE
        WHEN TRY_TO_DATE(RETURN_DATE, 'YYYY-MM-DD') IS NOT NULL THEN TRY_TO_DATE(RETURN_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(RETURN_DATE, 'DD/MM/YYYY') IS NOT NULL THEN TRY_TO_DATE(RETURN_DATE, 'DD/MM/YYYY')
        ELSE NULL
    END                                         AS RETURN_DATE,

    TRY_TO_DATE(CREATED_AT, 'YYYY-MM-DD')       AS CREATED_AT,

    -- ── AUDIT COLUMNS ────────────────────────────────────────
    SRC_FILE_NAME,
    RAW_LOAD_TIMESTAMP,
    RAW_BATCH_ID,
    CURRENT_TIMESTAMP()                         AS SILVER_LOAD_TIMESTAMP

FROM {{ source('BRONZE', 'BRONZE_ORDER_ITEMS') }}