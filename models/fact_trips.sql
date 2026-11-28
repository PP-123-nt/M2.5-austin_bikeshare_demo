SELECT
  trip_id,
  subscriber_type,
  bike_id,
  bike_type,
  start_time,
  CAST(start_station_id AS INT64) AS start_station_id,
  CASE
    WHEN REGEXP_CONTAINS(end_station_id, r'^[0-9]+$') THEN CAST(end_station_id AS INT64)
  END AS end_station_id,
  duration_minutes
FROM {{ source('austin_bikeshare', 'bikeshare_trips') }}
WHERE trip_id IS NOT NULL
