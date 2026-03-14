{#
  openFDA hands dates over as 'YYYYMMDD' strings, and plenty of them are junk
  ('00000000', partial years, empty). Parsing that safely is the ONE spot where
  DuckDB, BigQuery and Snowflake genuinely disagree, so I keep it isolated here
  behind adapter.dispatch. Everything else in the project is plain SQL that runs
  the same on all three - which is exactly what let me move off Snowflake onto
  DuckDB without rewriting the models.
#}
{% macro parse_fda_date(col) %}
    {{ return(adapter.dispatch('parse_fda_date', 'fda_device_events')(col)) }}
{% endmacro %}

{% macro default__parse_fda_date(col) %}
    try_cast(nullif({{ col }}, '') as date)
{% endmacro %}

{% macro duckdb__parse_fda_date(col) %}
    try_strptime(nullif({{ col }}, ''), '%Y%m%d')::date
{% endmacro %}

{% macro bigquery__parse_fda_date(col) %}
    safe.parse_date('%Y%m%d', nullif({{ col }}, ''))
{% endmacro %}

{% macro snowflake__parse_fda_date(col) %}
    try_to_date(nullif({{ col }}, ''), 'YYYYMMDD')
{% endmacro %}
