-- Small outcome dimension with a severity ordering, so charts and the risk
-- model can reason about "how bad" an event was and not just its label.
select
    {{ dbt_utils.generate_surrogate_key(['event_type_key']) }} as event_type_sk,
    event_type_key as event_type,
    event_type_key = 'Death'                as is_death,
    event_type_key in ('Death', 'Injury')   as is_serious,
    case event_type_key
        when 'Death' then 4
        when 'Injury' then 3
        when 'Malfunction' then 2
        when 'Other' then 1
        else 0
    end                                     as severity_rank
from (
    select distinct event_type_key
    from {{ ref('int_device_events_enriched') }}
) as t
