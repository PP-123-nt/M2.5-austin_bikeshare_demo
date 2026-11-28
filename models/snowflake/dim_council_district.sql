WITH districts AS (
  SELECT DISTINCT council_district AS district_id
  FROM {{ source('austin_bikeshare', 'bikeshare_stations') }}
  WHERE council_district IS NOT NULL

  UNION DISTINCT

  SELECT -1 AS district_id
)

SELECT
  district_id,
  IF(
    district_id = -1,
    'Unknown',
    CONCAT('Council District ', CAST(district_id AS STRING))
  ) AS district_name
FROM districts
