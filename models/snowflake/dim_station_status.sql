WITH statuses AS (
  SELECT DISTINCT
    CASE status
      WHEN 'active' THEN 1
      WHEN 'closed' THEN 2
      ELSE -1
    END AS status_id
  FROM {{ source('austin_bikeshare', 'bikeshare_stations') }}

  UNION DISTINCT

  SELECT -1 AS status_id
)

SELECT
  status_id,
  CASE status_id
    WHEN 1 THEN 'Active'
    WHEN 2 THEN 'Closed'
    ELSE 'Unknown'
  END AS status_name
FROM statuses
