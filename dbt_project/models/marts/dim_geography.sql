{{ config(materialized='table') }}

select
    md5('address:' || a.address_id::text) as geography_key,
    a.address_id,
    a.city,
    a.state_key,
    coalesce(r.state_name, a.state) as state_name,
    a.country,
    r.region
from {{ ref('stg_addresses') }} as a
left join {{ ref('state_regions') }} as r
    on a.state_key = r.state_key
    and a.country = 'NIGERIA'
