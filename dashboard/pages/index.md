---
title: FDA cardiovascular device safety
---

Adverse-event reports for cardiovascular devices, pulled from the openFDA MAUDE
database (reports received Jan-Feb 2024) and modelled by the dbt pipeline in this
repo. Most reports are malfunctions. A small, important slice ended in a death,
and that is what the numbers below are really about.

```sql overview
select
  count(*) as reports,
  sum(case when is_death then 1 else 0 end) as deaths,
  avg(case when is_death then 1.0 else 0 end) as death_rate
from device_safety.mart
```

<BigValue data={overview} value=reports fmt=num0/>
<BigValue data={overview} value=deaths fmt=num0/>
<BigValue data={overview} value=death_rate fmt=pct2/>

## Which device types carry the most risk?

Death rate varies a lot by device type. Leadless pacemakers and a few catheter
types sit well above the average report.

```sql by_device
select
  device_name,
  count(*) as reports,
  sum(case when is_death then 1 else 0 end) as deaths,
  avg(case when is_death then 1.0 else 0 end) as death_rate
from device_safety.mart
group by 1
having count(*) >= 100
order by death_rate desc
limit 12
```

<BarChart data={by_device} x=device_name y=death_rate swapXY=true yFmt=pct1 title="Death rate by device type (100+ reports)"/>

## Reports by FDA risk class

```sql by_class
select
  device_class,
  count(*) as reports,
  sum(case when is_death then 1 else 0 end) as deaths
from device_safety.mart
where device_class is not null
group by 1
order by 1
```

<BarChart data={by_class} x=device_class y=reports title="Reports by device risk class"/>

## The devices behind the deaths

```sql top_devices
select
  device_name,
  count(*) as reports,
  sum(case when is_death then 1 else 0 end) as deaths
from device_safety.mart
group by 1
order by deaths desc
limit 10
```

<DataTable data={top_devices} rows=10/>
