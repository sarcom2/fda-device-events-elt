-- Star-schema fact: one row per MDR report. Foreign keys point at the four
-- dims (regenerated from the same coalesced keys the dims group on, so they
-- always match). Low-cardinality descriptive fields ride along as degenerate
-- dimensions instead of getting their own tiny tables.
with e as (
    select * from {{ ref('int_device_events_enriched') }}
)

select
    -- natural / degenerate keys
    mdr_report_key,
    report_number,

    -- foreign keys
    {{ dbt_utils.generate_surrogate_key(['product_code_key']) }} as device_sk,
    {{ dbt_utils.generate_surrogate_key(['manufacturer_key']) }} as manufacturer_sk,
    {{ dbt_utils.generate_surrogate_key(['event_type_key']) }}   as event_type_sk,
    {{ dbt_utils.generate_surrogate_key(['date_received']) }}    as date_received_sk,

    -- degenerate dimensions
    report_source_code,
    reporter_occupation_code,
    source_type,
    device_operator,
    implant_flag,
    patient_sex,
    patient_age_band,
    primary_product_problem,

    -- dates
    date_received,
    date_of_event,
    days_event_to_report,

    -- measures / flags
    number_devices_in_event,
    number_patients_in_event,
    patient_age,
    has_product_problem,
    has_remedial_action,
    is_serious,
    is_death
from e
