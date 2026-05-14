{{
    config(
        materialized = 'table',
        alias        = 'SILVER_CUSTOMERS'
    )
}}


SELECT

    -- ── PRIMARY KEY ──────────────────────────────────────────
    CUSTOMER_ID,

    -- ── NAME CLEANING ────────────────────────────────────────
    -- TRIM WHITESPACE + INITCAP
    CASE
        WHEN TRIM(FIRST_NAME) IS NULL OR TRIM(FIRST_NAME) = ''
        THEN 'UNKNOWN'
        ELSE INITCAP(TRIM(FIRST_NAME))
    END                                         AS FIRST_NAME,

    CASE
        WHEN TRIM(LAST_NAME) IS NULL OR TRIM(LAST_NAME) = ''
        THEN 'UNKNOWN'
        ELSE INITCAP(TRIM(LAST_NAME))
    END                                         AS LAST_NAME,

    -- FULL NAME DERIVED COLUMN
    INITCAP(TRIM(COALESCE(FIRST_NAME, '')))
    || ' ' ||
    INITCAP(TRIM(COALESCE(LAST_NAME, '')))      AS FULL_NAME,

    -- ── EMAIL CLEANING ───────────────────────────────────────
    -- NULL OUT INVALID EMAILS (NO @ OR CONTAINS -AT-)
    CASE
        WHEN EMAIL IS NULL OR TRIM(EMAIL) = ''           THEN NULL
        WHEN EMAIL NOT LIKE '%@%'                        THEN NULL
        WHEN EMAIL LIKE '%-AT-%'                         THEN NULL
        WHEN EMAIL LIKE '%@'                             THEN NULL
        ELSE LOWER(TRIM(EMAIL))
    END                                         AS EMAIL,

    -- FLAG INVALID EMAILS
    CASE
        WHEN EMAIL IS NULL OR TRIM(EMAIL) = ''           THEN 'MISSING'
        WHEN EMAIL NOT LIKE '%@%'                        THEN 'INVALID'
        WHEN EMAIL LIKE '%-AT-%'                         THEN 'INVALID'
        WHEN EMAIL LIKE '%@'                             THEN 'INVALID'
        ELSE 'VALID'
    END                                         AS EMAIL_STATUS,

    -- ── PHONE CLEANING ───────────────────────────────────────
    -- REMOVE ALL NON-NUMERIC CHARACTERS EXCEPT +
    CASE
        WHEN PHONE IS NULL OR TRIM(PHONE) = '' THEN NULL
        WHEN PHONE LIKE '#%'                   THEN NULL
        ELSE REGEXP_REPLACE(TRIM(PHONE), '[^0-9+]', '')
    END                                         AS PHONE,

    -- ── DATE OF BIRTH CLEANING ───────────────────────────────
    -- TRY MULTIPLE DATE FORMATS, REJECT FUTURE DATES
    CASE
        WHEN DATE_OF_BIRTH IS NULL OR TRIM(DATE_OF_BIRTH) = ''
            THEN NULL
        WHEN TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD') IS NOT NULL
            AND TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD') < CURRENT_DATE()
            THEN TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(DATE_OF_BIRTH, 'DD/MM/YYYY') IS NOT NULL
            AND TRY_TO_DATE(DATE_OF_BIRTH, 'DD/MM/YYYY') < CURRENT_DATE()
            THEN TRY_TO_DATE(DATE_OF_BIRTH, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(DATE_OF_BIRTH, 'MM-DD-YYYY') IS NOT NULL
            AND TRY_TO_DATE(DATE_OF_BIRTH, 'MM-DD-YYYY') < CURRENT_DATE()
            THEN TRY_TO_DATE(DATE_OF_BIRTH, 'MM-DD-YYYY')
        WHEN TRY_TO_DATE(DATE_OF_BIRTH, 'DD-MON-YYYY') IS NOT NULL
            AND TRY_TO_DATE(DATE_OF_BIRTH, 'DD-MON-YYYY') < CURRENT_DATE()
            THEN TRY_TO_DATE(DATE_OF_BIRTH, 'DD-MON-YYYY')
        ELSE NULL
    END                                         AS DATE_OF_BIRTH,

    -- AGE DERIVED COLUMN
    CASE
        WHEN TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD') IS NOT NULL
            AND TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD') < CURRENT_DATE()
            THEN DATEDIFF(YEAR, TRY_TO_DATE(DATE_OF_BIRTH, 'YYYY-MM-DD'), CURRENT_DATE())
        ELSE NULL
    END                                         AS AGE,

    -- ── GENDER STANDARDISATION ───────────────────────────────
    CASE
        WHEN UPPER(TRIM(GENDER)) IN ('M', 'MALE')   THEN 'MALE'
        WHEN UPPER(TRIM(GENDER)) IN ('F', 'FEMALE') THEN 'FEMALE'
        ELSE 'UNKNOWN'
    END                                         AS GENDER,

    -- ── ADDRESS CLEANING ─────────────────────────────────────
    NULLIF(TRIM(ADDRESS_LINE1), '')             AS ADDRESS_LINE1,
    NULLIF(TRIM(ADDRESS_LINE2), '')             AS ADDRESS_LINE2,
    INITCAP(TRIM(CITY))                         AS CITY,
    INITCAP(TRIM(STATE))                        AS STATE,

    -- COUNTRY STANDARDISATION
    CASE
        WHEN UPPER(TRIM(COUNTRY)) IN ('INDIA', 'IND', 'IN') THEN 'INDIA'
        ELSE INITCAP(TRIM(COUNTRY))
    END                                         AS COUNTRY,

    -- POSTAL CODE CLEANING
    CASE
        WHEN POSTAL_CODE IS NULL                THEN NULL
        WHEN TRIM(POSTAL_CODE) = 'N/A'          THEN NULL
        WHEN LENGTH(TRIM(POSTAL_CODE)) < 5      THEN NULL
        ELSE TRIM(POSTAL_CODE)
    END                                         AS POSTAL_CODE,

    -- ── REGISTRATION DATE CLEANING ───────────────────────────
    CASE
        WHEN TRY_TO_DATE(REGISTRATION_DATE, 'YYYY-MM-DD')  IS NOT NULL THEN TRY_TO_DATE(REGISTRATION_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(REGISTRATION_DATE, 'DD/MM/YYYY')  IS NOT NULL THEN TRY_TO_DATE(REGISTRATION_DATE, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(REGISTRATION_DATE, 'DD-MON-YYYY') IS NOT NULL THEN TRY_TO_DATE(REGISTRATION_DATE, 'DD-MON-YYYY')
        WHEN TRY_TO_DATE(REGISTRATION_DATE, 'MM/DD/YYYY')  IS NOT NULL THEN TRY_TO_DATE(REGISTRATION_DATE, 'MM/DD/YYYY')
        ELSE NULL
    END                                         AS REGISTRATION_DATE,

    -- ── CUSTOMER SEGMENT STANDARDISATION ─────────────────────
    CASE
        WHEN UPPER(TRIM(CUSTOMER_SEGMENT)) = 'VIP'     THEN 'VIP'
        WHEN UPPER(TRIM(CUSTOMER_SEGMENT)) = 'REGULAR' THEN 'REGULAR'
        WHEN UPPER(TRIM(CUSTOMER_SEGMENT)) = 'NEW'     THEN 'NEW'
        ELSE 'UNKNOWN'
    END                                         AS CUSTOMER_SEGMENT,

    -- ── IS_ACTIVE STANDARDISATION ────────────────────────────
    CASE
        WHEN UPPER(TRIM(IS_ACTIVE)) IN ('Y', '1', 'TRUE', 'YES') THEN TRUE
        WHEN UPPER(TRIM(IS_ACTIVE)) IN ('N', '0', 'FALSE', 'NO') THEN FALSE
        ELSE NULL
    END                                         AS IS_ACTIVE,

    -- ── AUDIT COLUMNS ────────────────────────────────────────
    SRC_FILE_NAME,
    RAW_LOAD_TIMESTAMP,
    RAW_BATCH_ID,
    CURRENT_TIMESTAMP()                         AS SILVER_LOAD_TIMESTAMP

FROM {{ source('BRONZE', 'BRONZE_CUSTOMERS') }}
