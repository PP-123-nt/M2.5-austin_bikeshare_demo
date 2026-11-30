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
Because `fact_trips.sql` is in the root `models/` folder, its schema tests are defined here. | test defined in `models/schema.yml`

| Model | Column | Test | Logic / Purpose |
| :--- | :--- | :--- | :--- |
| `fact_trips` | `trip_id` | `unique` | Ensures no duplicate trip records exist. |
| `fact_trips` | `trip_id` | `not_null` | Ensures every trip has a valid ID. |
| `fact_trips` | `start_station_id` | `relationships` | Validates that the starting station exists in `dim_station.station_id`. |
| `fact_trips` | `end_station_id` | `relationships` | Validates that the ending station exists in `dim_station.station_id`. |

### 2. `models/star/schema.yml` (Star Dimension Tests)
Ensures the primary dimension is unique and foreign keys correctly point to the Snowflake sub-dimensions. | test defined in `models/star/schema.yml`

| Model | Column | Test | Logic / Purpose |
| :--- | :--- | :--- | :--- |
| `dim_station` | `station_id` | `unique`, `not_null` | Primary key validation. |
| `dim_station` | `district_id` | `not_null`, `relationships` | Must not be null (handled via `IFNULL` in snapshot). Must exist in `dim_council_district.district_id`. |
| `dim_station` | `status_id` | `not_null`, `relationships` | Must not be null. Must exist in `dim_station_status.status_id`. |

### 3. `models/snowflake/schema.yml` (Snowflake Sub-dimension Tests)
Ensures the newly normalized tables have valid primary keys. | test defined in `models/snowflake/schema.yml`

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

---

## 🧮🧮 Test "Formulas"

When you run `dbt test`, dbt takes the YAML definitions above and compiles them into **SQL queries**.

**The golden rule of dbt tests**: A test passes if the query returns 0 rows. If it returns 1 or more rows, the test fails.

Here are the formulas dbt uses for the tests in your project:

#### 1. `unique` Test Formula
It groups by the column and looks for counts greater than 1.

```sql
SELECT 
    trip_id, 
    COUNT(*) as n_records
FROM `your_project.austin_bikeshare_demo.fact_trips`
GROUP BY trip_id
HAVING COUNT(*) > 1
```
*If a `trip_id` appears twice, it returns a row, and the test fails.*

#### 2. `not_null` Test Formula
It simply filters for nulls.

```sql
SELECT *
FROM `your_project.austin_bikeshare_demo_star.dim_station`
WHERE district_id IS NULL
```
*If even one row has a null `district_id`, it returns that row, and the test fails.*

#### 3. `relationships` Test Formula
It looks for values in the child table (Fact) that do not exist in the parent table (Dimension).

```sql
SELECT 
    child.start_station_id
FROM `your_project.austin_bikeshare_demo.fact_trips` AS child
LEFT JOIN `your_project.austin_bikeshare_demo_star.dim_station` AS parent
    ON child.start_station_id = parent.station_id
WHERE child.start_station_id IS NOT NULL 
  AND parent.station_id IS NULL
```
*If a trip has a `start_station_id` that isn't in `dim_station`, it returns a row, and the test fails.*

#### 🚨🚨 How to see this in your actual project 🚨🚨
You can actually see the exact SQL formulas dbt generated for your specific project after you run the tests.

*   Open your terminal and run `dbt test`.
*   Even if they fail, open your project folder in VS Code.
*   Navigate to the `target/compiled/` folder.
*   Inside, you will find your models folder structure (e.g., `target/compiled/austin_bikeshare_demo/models/schema.yml/`).
*   You will see `.sql` files like `unique_fact_trips_trip_id.sql` and `not_null_dim_station_district_id.sql`.
*   Open those files—that is the exact formula dbt ran against BigQuery!

<img width="344" height="523" alt="image" src="https://github.com/user-attachments/assets/23db0bfd-6598-4dfe-aa11-927396d4e687" />

<br>

<img width="484" height="188" alt="image" src="https://github.com/user-attachments/assets/0bba3689-7f0c-47e6-aa5a-2f2092738f55" />
<img width="650" height="388" alt="image" src="https://github.com/user-attachments/assets/7e687274-9718-4b17-9b16-151e619937f2" />
<img width="687" height="387" alt="image" src="https://github.com/user-attachments/assets/5b24d707-7c35-4758-8700-73f6184d8895" />
<img width="479" height="338" alt="image" src="https://github.com/user-attachments/assets/a129ed28-6b9f-4a4c-abb9-74a5739132cc" />







