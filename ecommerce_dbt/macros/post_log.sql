{% macro post_log() %}

    UPDATE {{ this.database }}.{{ this.schema }}.MODEL_RUN_LOG
    SET
        RUN_STATUS          = 'SUCCESS',
        ROWS_AFTER_RUN      = (SELECT COUNT(*) FROM {{ this }}),
        ROWS_INSERTED       = (SELECT COUNT(*) FROM {{ this }}),
        RUN_COMPLETED_AT    = CURRENT_TIMESTAMP(),
        EXECUTION_TIME_SECS = DATEDIFF(
                                SECOND,
                                RUN_STARTED_AT,
                                CURRENT_TIMESTAMP()
                              )
    WHERE LOG_ID = (
        SELECT LOG_ID
        FROM {{ this.database }}.{{ this.schema }}.MODEL_RUN_LOG
        WHERE MODEL_NAME = '{{ this.name }}'
          AND RUN_STATUS = 'STARTED'
        ORDER BY RUN_STARTED_AT DESC
        LIMIT 1
    )

{% endmacro %}