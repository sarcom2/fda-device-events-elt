{#
  dbt's built-in safe_cast is only actually "safe" on warehouses that ship a
  native safe/try cast. On DuckDB it falls back to a plain CAST, which blows up
  on openFDA's empty-string numerics ('' -> INT). So I dispatch it myself:
  try_cast everywhere (DuckDB and Snowflake both have it), safe_cast on BigQuery.
  Same trick as parse_fda_date - isolate the one thing the warehouses disagree on.
#}
{% macro safe_number(col, type) %}
    {{ return(adapter.dispatch('safe_number', 'fda_device_events')(col, type)) }}
{% endmacro %}

{% macro default__safe_number(col, type) %}
    try_cast({{ col }} as {{ type }})
{% endmacro %}

{% macro bigquery__safe_number(col, type) %}
    safe_cast({{ col }} as {{ type }})
{% endmacro %}
