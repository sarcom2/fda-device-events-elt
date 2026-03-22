-- One trustworthy row per report. Two jobs here:
--   1) dedup - the same MDR report key can show up more than once, so keep the
--      most recently loaded copy (dbt_utils.deduplicate).
--   2) add the derived features + a coalesced "*_key" for each dimension key so
--      every fact row is guaranteed to match a dimension member (no orphan FKs).

with deduped as (
    {{ dbt_utils.deduplicate(
        relation=ref('stg_openfda__device_events'),
        partition_by='mdr_report_key',
        order_by='_loaded_at desc'
    ) }}
)

select
    deduped.*,

    -- dimension keys, coalesced so nothing falls through the joins downstream
    coalesce(product_code, 'UNKNOWN')       as product_code_key,
    coalesce(manufacturer_name, 'UNKNOWN')  as manufacturer_key,
    coalesce(event_type, 'UNKNOWN')         as event_type_key,

    -- derived features
    product_problems is not null            as has_product_problem,
    remedial_action is not null             as has_remedial_action,
    {{ dbt.split_part('product_problems', "'|'", 1) }} as primary_product_problem,
    case
        when patient_age is null then 'Unknown'
        when patient_age < 18 then '0-17'
        when patient_age < 40 then '18-39'
        when patient_age < 65 then '40-64'
        when patient_age < 80 then '65-79'
        else '80+'
    end                                     as patient_age_band,

    -- reporting lag: days between the event happening and FDA receiving the report
    {{ dbt.datediff('date_of_event', 'date_received', 'day') }} as days_event_to_report

from deduped
