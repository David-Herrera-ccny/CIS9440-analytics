-- Clean and standardize NYC DOE school bus breakdown and delay data 
-- One row per breakdown/delay incident

WITH source AS ( 
    SELECT * FROM {{ source('raw', 'source_bus_breakdowns_delays') }}
), -- Easier to refer to the dbt reference to a long name table this way 


cleaned AS (
    SELECT
        --Identifiers
        CAST(busbreakdown_id AS STRING) AS breakdown_id,
        CAST(incident_number AS STRING) AS incident_number,
        CAST(school_year AS STRING) AS school_year,

        -- Date/Time: Using SAFE_CAST to return NULL instead of failing on bad values
        SAFE_CAST(occurred_on AS TIMESTAMP) AS occurred_on,
        -- Invalid created_on set to NULL
        CASE
            WHEN SAFE_CAST(created_on AS TIMESTAMP) < TIMESTAMP_SUB(SAFE_CAST(occurred_on AS TIMESTAMP), INTERVAL 1 DAY)
            OR SAFE_CAST(created_on AS TIMESTAMP) > CURRENT_TIMESTAMP()
            THEN NULL
            ELSE SAFE_CAST(created_on AS TIMESTAMP)
        END AS created_on,
        SAFE_CAST(informed_on AS TIMESTAMP) AS informed_on,
        NULLIF(SAFE_CAST(last_updated_on AS TIMESTAMP), TIMESTAMP '1900-01-01 00:00:00') AS last_updated_on, -- Uses the timestamp as a placeholder for "Never Updated"; convert to NULL so it's not treated as a real date

        -- Incident details
        UPPER(TRIM(CAST(breakdown_or_running_late AS STRING))) AS incident_type,
        CAST(reason AS STRING) AS reason,
        CAST(run_type AS STRING) AS run_type,
        CAST(school_age_or_prek AS STRING) AS school_age_or_prek,
        CAST(how_long_delayed AS STRING) AS how_long_delayed_raw, --free text; parse later if needed
        SAFE_CAST(number_of_students_on_the_bus AS INT64) AS students_on_bus,

        -- Bus/Operator
        CAST(bus_no AS STRING) AS bus_no,
        CAST(route_number AS STRING) AS route_number,
        CAST(bus_company_name AS STRING) AS bus_company_name,
        CAST(schools_serviced AS STRING) AS schools_serviced,

        -- Notifications
        CAST(has_contractor_notified_schools AS STRING) AS notified_schools,
        CAST(has_contractor_notified_parents AS STRING) AS notified_parents,
        CAST(have_you_alerted_opt AS STRING) AS alerted_opt,

        -- Location: renamed to Borough and standardized to match stg_nyc_311_dot
        CASE
            WHEN UPPER(TRIM(boro)) IN ('MANHATTAN', 'NEW YORK COUNTY') THEN 'Manhattan'
            WHEN UPPER(TRIM(boro)) IN ('BRONX', 'THE BRONX') THEN 'Bronx'
            WHEN UPPER(TRIM(boro)) IN ('BROOKLYN', 'KINGS COUNTY') THEN 'Brooklyn'
            WHEN UPPER(TRIM(boro)) IN ('QUEENS', 'QUEENS COUNTY') THEN 'Queens'
            WHEN UPPER(TRIM(boro)) IN ('STATEN ISLAND', 'RICHMOND COUNTY') THEN 'Staten Island'
            WHEN UPPER(TRIM(boro)) IN ('ALL BOROUGHS') OR boro IS NULL THEN 'UNKNOWN or CITYWIDE'
            ELSE 'OUTSIDE NYC' -- filtered out, but kept as safety net
        END AS borough,

        -- No zip in this source, NULL placeholder for union of both sources
        CAST(NULL AS STRING) AS zip,

        -- Metadata
        CURRENT_TIMESTAMP() AS _stg_loaded_at

    FROM source
    WHERE busbreakdown_id IS NOT NULL
    AND occurred_on IS NOT NULL

    -- To keep only NYC
    AND (
        UPPER(TRIM(boro)) IN ('MANHATTAN', 'NEW YORK COUNTY', 'BRONX', 'THE BRONX', 
                              'BROOKLYN', 'KINGS COUNTY', 'QUEENS', 'QUEENS COUNTY', 
                              'STATEN ISLAND', 'RICHMOND COUNTY', 'ALL BOROUGHS')
        OR boro IS NULL
    )
    -- Same 7 year interval as stg_nyc_311_dot; Excludes impossible future event dates
    AND CAST(SAFE_CAST(occurred_on AS TIMESTAMP) AS DATE) >= DATE_SUB(CURRENT_DATE(), INTERVAL 7 YEAR)
    AND SAFE_CAST(occurred_on AS TIMESTAMP) <= CURRENT_TIMESTAMP()

    -- Deduplicate
    -- Timestamp placeholders are treated as NULLS and sorted last
    QUALIFY ROW_NUMBER() OVER (PARTITION BY busbreakdown_id 
                               ORDER BY NULLIF(SAFE_CAST(last_updated_on AS TIMESTAMP), TIMESTAMP '1900-01-01 00:00:00') DESC NULLS LAST,
                               SAFE_CAST(created_on AS TIMESTAMP) DESC) = 1
)

SELECT * FROM cleaned
