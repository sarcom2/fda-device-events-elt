-- Device dimension at FDA product-code grain (the device *type*). Brand and
-- manufacturer vary report to report, so they don't live here. I keep the
-- attributes that are stable for a product code and take max() as a cheap,
-- deterministic "pick one" when the feed spells a label two ways.
select
    {{ dbt_utils.generate_surrogate_key(['product_code_key']) }} as device_sk,
    product_code_key as product_code,
    max(device_name)       as device_name,
    max(device_class)      as device_class,
    max(medical_specialty) as medical_specialty,
    max(regulation_number) as regulation_number,
    count(*)               as n_reports
from {{ ref('int_device_events_enriched') }}
group by product_code_key
