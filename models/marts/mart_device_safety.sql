-- Analytics-ready, denormalised view of the fact + its dims. This is what the
-- Evidence dashboard reads, and what I export as the training table for the
-- risk-model project (project 2). One row per report.
select
    f.mdr_report_key,
    f.report_number,

    -- device
    d.product_code,
    d.device_name,
    d.device_class,
    d.medical_specialty,
    m.manufacturer_name,

    -- outcome
    et.event_type,
    et.severity_rank,
    f.is_serious,
    f.is_death,

    -- context / candidate features for the model
    f.report_source_code,
    f.reporter_occupation_code,
    f.source_type,
    f.device_operator,
    f.implant_flag,
    f.patient_sex,
    f.patient_age,
    f.patient_age_band,
    f.has_product_problem,
    f.primary_product_problem,
    f.has_remedial_action,
    f.number_devices_in_event,
    f.number_patients_in_event,
    f.days_event_to_report,

    -- dates
    f.date_received,
    dd.year  as received_year,
    dd.month as received_month
from {{ ref('fact_adverse_event') }} as f
left join {{ ref('dim_device') }} as d       on f.device_sk = d.device_sk
left join {{ ref('dim_manufacturer') }} as m on f.manufacturer_sk = m.manufacturer_sk
left join {{ ref('dim_event_type') }} as et  on f.event_type_sk = et.event_type_sk
left join {{ ref('dim_date') }} as dd         on f.date_received_sk = dd.date_sk
