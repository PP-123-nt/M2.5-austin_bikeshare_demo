{% snapshot station_snapshot %}

{{
  config(
    target_schema='snapshots',
    unique_key='station_id',
    strategy='timestamp',
    updated_at='updated_at',
  )
}}

WITH stations AS (
  SELECT
    station_id,
    name AS station_name,
    status,
    address,
    city_asset_number,
    property_type,
    number_of_docks,
    power_type,
    council_district,
    modified_date
  FROM {{ source('austin_bikeshare', 'bikeshare_stations') }}
  WHERE station_id IS NOT NULL
),

trip_station_ids AS (
  SELECT DISTINCT station_id
  FROM (
    SELECT start_station_id AS station_id
    FROM {{ source('austin_bikeshare', 'bikeshare_trips') }}
    WHERE start_station_id IS NOT NULL

    UNION DISTINCT

    SELECT CAST(end_station_id AS INT64) AS station_id
    FROM {{ source('austin_bikeshare', 'bikeshare_trips') }}
    WHERE REGEXP_CONTAINS(end_station_id, r'^[0-9]+$')
  )
),

station_rows AS (
  SELECT
    station_id,
    station_name,
    IFNULL(address, 'Unknown') AS address,
    IFNULL(city_asset_number, -1) AS city_asset_number,
    IFNULL(property_type, 'Unknown') AS property_type,
    number_of_docks,
    IFNULL(power_type, 'Unknown') AS power_type,
    modified_date,
    IFNULL(council_district, -1) AS district_id,
    CASE status
      WHEN 'active' THEN 1
      WHEN 'closed' THEN 2
      ELSE -1
    END AS status_id,
    IFNULL(CAST(modified_date AS TIMESTAMP), TIMESTAMP '2000-01-01 00:00:00 UTC') AS updated_at
  FROM stations

  UNION ALL

  SELECT
    trip_station_ids.station_id,
    'Unknown' AS station_name,
    'Unknown' AS address,
    -1 AS city_asset_number,
    'Unknown' AS property_type,
    CAST(NULL AS INT64) AS number_of_docks,
    'Unknown' AS power_type,
    CAST(NULL AS TIMESTAMP) AS modified_date,
    -1 AS district_id,
    -1 AS status_id,
    TIMESTAMP '2000-01-01 00:00:00 UTC' AS updated_at
  FROM trip_station_ids
  LEFT JOIN stations USING (station_id)
  WHERE stations.station_id IS NULL
)

SELECT *
FROM station_rows
QUALIFY ROW_NUMBER() OVER (PARTITION BY station_id ORDER BY updated_at DESC) = 1

{% endsnapshot %}
