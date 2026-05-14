{% macro pre_log() %}

    INSERT INTO {{ this.database }}.{{ this.schema }}.MODEL_RUN_LOG (
        MODEL_NAME,
        TARGET_DATABASE,
        TARGET_SCHEMA,
        TARGET_TABLE,
        LAYER,
        RUN_STATUS,
        ROWS_BEFORE_RUN,
        RUN_STARTED_AT
    )
    SELECT
        '{{ this.name }}',
        '{{ this.database }}',
        '{{ this.schema }}',
        '{{ this.identifier }}',
        UPPER('{{ config.get("tags")[0] }}'),
        'STARTED',

        CASE
            WHEN EXISTS (
                SELECT 1
                FROM {{ this.database }}.INFORMATION_SCHEMA.TABLES
                WHERE TABLE_SCHEMA = UPPER('{{ this.schema }}')
                  AND TABLE_NAME   = UPPER('{{ this.identifier }}')
            )
            THEN (SELECT COUNT(*) FROM {{ this }})
            ELSE 0
        END,

        CURRENT_TIMESTAMP()

{% endmacro %}