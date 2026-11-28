SELECT
  station_id,
  station_name,
  address,
  city_asset_number,
  property_type,
  number_of_docks,
  power_type,
  modified_date,
  district_id,
  status_id
FROM {{ ref('station_snapshot') }}
WHERE dbt_valid_to IS NULL
