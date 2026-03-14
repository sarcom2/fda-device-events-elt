-- Clean, typed layer right on top of the raw openFDA landing table.
-- No joins or business logic yet - just make the columns trustworthy:
-- parse the 'YYYYMMDD' strings into real dates, turn openFDA's empty strings
-- into proper NULLs, uppercase the text I'll group on later, and safe_cast the
-- numeric-ish fields (openFDA sends them as strings and some are junk).

with source as (
    select * from {{ source('raw_openfda', 'device_events') }}
),

cleaned as (
    select
        cast(report_number as {{ dbt.type_string() }})        as report_number,
        cast(mdr_report_key as {{ dbt.type_string() }})       as mdr_report_key,

        nullif(trim(event_type), '')                          as event_type,
        {{ parse_fda_date('date_received') }}                 as date_received,
        {{ parse_fda_date('date_of_event') }}                 as date_of_event,

        nullif(trim(report_source_code), '')                  as report_source_code,
        nullif(trim(reporter_occupation_code), '')            as reporter_occupation_code,
        nullif(trim(source_type), '')                         as source_type,
        nullif(trim(product_problems), '')                    as product_problems,
        nullif(trim(remedial_action), '')                     as remedial_action,
        {{ safe_number('number_devices_in_event', api.Column.translate_type('integer')) }}  as number_devices_in_event,
        {{ safe_number('number_patients_in_event', api.Column.translate_type('integer')) }} as number_patients_in_event,

        nullif(trim(upper(brand_name)), '')                   as brand_name,
        nullif(trim(upper(generic_name)), '')                 as generic_name,
        nullif(trim(upper(manufacturer_name)), '')            as manufacturer_name,
        nullif(trim(upper(device_report_product_code)), '')   as product_code,
        nullif(trim(device_operator), '')                     as device_operator,
        nullif(trim(implant_flag), '')                        as implant_flag,
        nullif(trim(device_class), '')                        as device_class,
        nullif(trim(device_name), '')                         as device_name,
        nullif(trim(medical_specialty), '')                   as medical_specialty,
        nullif(trim(regulation_number), '')                   as regulation_number,

        nullif(trim(upper(patient_sex)), '')                  as patient_sex,
        -- patient_age comes without a reliable unit in this feed, so I keep it
        -- but don't trust it much downstream.
        {{ safe_number('patient_age', api.Column.translate_type('float')) }} as patient_age,
        nullif(trim(patient_problems), '')                    as patient_problems,

        _loaded_at
    from source
)

select
    *,
    -- coalesce so the flags are always a real boolean even when event_type is
    -- blank (a null-vs-'Death' comparison would otherwise leak nulls in).
    coalesce(event_type = 'Death', false)                as is_death,
    coalesce(event_type in ('Death', 'Injury'), false)   as is_serious
from cleaned
