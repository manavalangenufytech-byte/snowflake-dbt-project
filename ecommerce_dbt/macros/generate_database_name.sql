{% macro generate_database_name(custom_database_name=none, node=none) -%}
    {%- if custom_database_name is not none -%}
        {{ custom_database_name | trim | upper }}
    {%- else -%}
        {{ target.database | trim | upper }}
    {%- endif -%}
{%- endmacro %}