-- Manufacturer dimension. openFDA names are messy (the same company shows up
-- spelled a dozen ways) - I uppercased them in staging, which is a blunt but
-- honest first pass. A real cleanup would need fuzzy matching; noted as a TODO.
select
    {{ dbt_utils.generate_surrogate_key(['manufacturer_key']) }} as manufacturer_sk,
    manufacturer_key as manufacturer_name,
    count(*) as n_reports
from {{ ref('int_device_events_enriched') }}
group by manufacturer_key
