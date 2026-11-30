# 📌📌 Austin Bikeshare dbt Project Documentation 📌📌

This document outlines the architecture, data lineage, and data quality testing strategy for the Austin Bikeshare dbt project. The project utilizes both **Star** and **Snowflake** schema methodologies to model public bikeshare data.

## 📁 Project Structure & Configuration

Based on `dbt_project.yml`, the models are organized into specific directories. This configuration dictates where and how the tables are materialized in BigQuery:

*   **`models/star/`**: Configured with `+materialized: table` and `+schema: star`. Builds to the `austin_bikeshare_demo_star` dataset.
*   **`models/snowflake/`**: Configured with `+materialized: table` and `+schema: snowflake`. Builds to the `austin_bikeshare_demo_snowflake` dataset.
*   **`models/` (Root)**: Contains `fact_trips.sql`. Because it sits outside the `star/` or `snowflake/` folders, it falls back to the default target dataset (`austin_bikeshare_demo`) and default materialization (view), unless explicitly overridden.
*   **`snapshots/`**: Contains historical tracking models, configured via the snapshot block to build in the `snapshots` dataset.

---

## 🔗 Data Connections & Sources

Data is ingested directly from the public BigQuery dataset. Connections are established using dbt's `source()` function, defined in `models/sources.yml`.

**Source Definition (`models/sources.yml`):**
*   **Database:** `bigquery-public-data`
*   **Schema:** `austin_bikeshare`
*   **Tables:**
    *   `bikeshare_trips`
    *   `bikeshare_stations`

---

## 🌊 Data Flow (Lineage)

The project follows a modular flow from raw sources to dimension/fact tables and finally to normalized sub-dimensions.

```text
[bigquery-public-data.austin_bikeshare]
  ├── bikeshare_stations
  │     ├──> (dim_council_district.sql)  --> Snowflake Sub-dimension
  │     ├──> (dim_station_status.sql)    --> Snowflake Sub-dimension
  │     └──> station_snapshot.sql (Snapshot)
  │            └──> (dim_station.sql)    --> Star Dimension
  │
  └── bikeshare_trips
        └──> (fact_trips.sql)            --> Fact Table (Root models/)
```

### Detailed Model Breakdown

#### 1. Snapshot: `station_snapshot.sql`
*   **Purpose:** Captures historical changes (Type-2 SCD) of station records.
*   **Logic:**
    *   Combines current station records from `bikeshare_stations` with any distinct station IDs found in the `bikeshare_trips` table that are missing from the stations table (handling orphaned foreign keys by creating "Unknown" station records).
    *   Uses `IFNULL` to handle missing `address`, `city_asset_number`, `property_type`, `power_type`, and `council_district`.
    *   Uses `CASE` statements to map the string `status` to integer `status_id`.
    *   Uses `QUALIFY ROW_NUMBER()` to ensure only the most recent record per station is captured in the snapshot.

#### 2. Star Schema Models (`models/star/` & `models/`)
*   **`models/star/dim_station.sql`:**
    *   **Source:** `ref('station_snapshot')`
    *   **Logic:** Selects only the *current* active records from the snapshot by filtering `WHERE dbt_valid_to IS NULL`.
*   **`models/fact_trips.sql`:** 
    *   **Source:** `source('austin_bikeshare', 'bikeshare_trips')`
    *   **Logic:** Casts `start_station_id` and `end_station_id` to `INT64`. Uses `REGEXP_CONTAINS` to filter out invalid string values in the `end_station_id` before casting. Filters out records where `trip_id` is null.

#### 3. Snowflake Schema Models (`models/snowflake/`)
*   **`dim_council_district.sql`:**
    *   **Source:** `source('austin_bikeshare', 'bikeshare_stations')`
    *   **Logic:** Extracts distinct `council_district` values. Handles NULLs by defaulting to `-1` (Unknown). Generates a human-readable `district_name` using `CONCAT`.
*   **`dim_station_status.sql`:**
    *   **Source:** `source('austin_bikeshare', 'bikeshare_stations')`
    *   **Logic:** Extracts distinct `status` values and maps them to integer IDs (`1` for active, `2` for closed, `-1` for unknown). Generates a `status_name`.

---

## 🧪 Data Quality & Test Logic

The project implements rigorous data testing using dbt's native generic tests (`unique`, `not_null`, `relationships`). The tests ensure referential integrity and data cleanliness across the Star and Snowflake schemas.

### 1. `models/schema.yml` (Root Folder Tests)
Because `fact_trips.sql` is in the root `models/` folder, its schema tests are defined here.

| Model | Column | Test | Logic / Purpose |
| :--- | :--- | :--- | :--- |
| `fact_trips` | `trip_id` | `unique` | Ensures no duplicate trip records exist. |
| `fact_trips` | `trip_id` | `not_null` | Ensures every trip has a valid ID. |
| `fact_trips` | `start_station_id` | `relationships` | Validates that the starting station exists in `dim_station.station_id`. |
| `fact_trips` | `end_station_id` | `relationships` | Validates that the ending station exists in `dim_station.station_id`. |

### 2. `models/star/schema.yml` (Star Dimension Tests)
Ensures the primary dimension is unique and foreign keys correctly point to the Snowflake sub-dimensions.

| Model | Column | Test | Logic / Purpose |
| :--- | :--- | :--- | :--- |
| `dim_station` | `station_id` | `unique`, `not_null` | Primary key validation. |
| `dim_station` | `district_id` | `not_null`, `relationships` | Must not be null (handled via `IFNULL` in snapshot). Must exist in `dim_council_district.district_id`. |
| `dim_station` | `status_id` | `not_null`, `relationships` | Must not be null. Must exist in `dim_station_status.status_id`. |

### 3. `models/snowflake/schema.yml` (Snowflake Sub-dimension Tests)
Ensures the newly normalized tables have valid primary keys.

| Model | Column | Test | Logic / Purpose |
| :--- | :--- | :--- | :--- |
| `dim_council_district` | `district_id` | `unique`, `not_null` | Primary key validation. |
| `dim_station_status` | `status_id` | `unique`, `not_null` | Primary key validation. |

---

## 🚀 Execution Commands

To build and test the entire pipeline from scratch:

```bash
# 1. Build snapshots, tables, and run all tests in the correct DAG order
dbt build
```

To run individual steps:
```bash
dbt snapshot    # Update historical data
dbt run         # Build models
dbt test        # Validate data quality
```

*(Note: If the `unique_fact_trips_trip_id` test fails, it indicates duplicates in the source data. Ensure the `fact_trips.sql` includes `QUALIFY ROW_NUMBER() OVER (PARTITION BY trip_id ORDER BY start_time DESC) = 1` at the end to deduplicate records before materialization.)*
