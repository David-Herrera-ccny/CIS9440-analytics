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
        CASE
            WHEN REPLACE(UPPER(TRIM(school_age_or_prek)), ' ', '-') = 'SCHOOL-AGE' THEN 'School-Age'
            ELSE TRIM(school_age_or_prek)
        END AS school_age_or_prek,
        CAST(how_long_delayed AS STRING) AS how_long_delayed_raw, --free text; parse later if needed
        
        -- Delay length standardized to bands
        CASE
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') IN ('0-15MIN', 'UPTO15MIN') THEN '0-15'
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') IN ('16-30MIN', '20MINS', '30MIN') THEN '16-30'
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') IN ('31-45MIN', '45MIN') THEN '31-45'
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') = '46-60MIN' THEN '46-60'
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') = '61-90MIN' THEN '61-90'
            WHEN REPLACE(UPPER(TRIM(how_long_delayed)), ' ', '') = 'MORETHAN90' THEN '90+'
            ELSE NULL
        END AS delay_band,

        CASE
            WHEN REPLACE(reason, '`',"'") = "Won't Start" THEN "Won't Start"
            WHEN LOWER(reason) = 'late return from field trip' THEN 'Late Return from Field Trip'
            ELSE NULLIF(TRIM(reason), '')
        END AS reason_clean,
        SAFE_CAST(number_of_students_on_the_bus AS INT64) AS students_on_bus,

        -- Bus/Operator
        CAST(bus_no AS STRING) AS bus_no,
        CAST(route_number AS STRING) AS route_number,
        CAST(bus_company_name AS STRING) AS bus_company_name,

        --Vendor name normalized: backticks, case, contract codes, punctuation, suffixes
        TRIM(REGEXP_REPLACE(
            TRIM(REGEXP_REPLACE(
                REGEXP_REPLACE(
                    REGEXP_REPLACE(UPPER(TRIM(REPLACE(bus_company_name, '`', "'"))), r'\s*\(.*$',''),
                r'[.,]', ' '),
            r'\s+', ' ')),
        r'(\s+(INC|CORP|COR|CO|LTD|LLC|COMPANY))+$', '')) AS vendor_norm,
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
    -- Same 2020-01-01 start as stg_nyc_311_dot; Excludes impossible future event dates
    AND CAST(SAFE_CAST(occurred_on AS TIMESTAMP) AS DATE) >= '2020-01-01'
    AND SAFE_CAST(occurred_on AS TIMESTAMP) <= CURRENT_TIMESTAMP()

    -- Deduplicate
    -- Timestamp placeholders are treated as NULLS and sorted last
    QUALIFY ROW_NUMBER() OVER (PARTITION BY busbreakdown_id 
                               ORDER BY NULLIF(SAFE_CAST(last_updated_on AS TIMESTAMP), TIMESTAMP '1900-01-01 00:00:00') DESC NULLS LAST,
                               SAFE_CAST(created_on AS TIMESTAMP) DESC) = 1
)

SELECT * EXCEPT (vendor_norm),
    CASE
        WHEN vendor_norm IN ('', 'BUS') THEN NULL
        WHEN REGEXP_CONTAINS(vendor_norm, r'^PHILLIPS? ?BUS ?(SERVICE)?$') THEN 'PHILLIP BUS SERVICE'
        WHEN vendor_norm = 'NYCSBUS' THEN 'NYC SCHOOL BUS UMBRELLA SERVICES'
        WHEN vendor_norm = 'G V C' THEN 'GVC'
        WHEN vendor_norm = 'CONSOLIDATED BUS TRANS' THEN 'CONSOLIDATED BUS TRANSIT'
        WHEN vendor_norm = 'RELIANT TRANS' THEN 'RELIANT TRANSPORTATION'
        WHEN vendor_norm = 'CAREFUL BUS SERVICE' THEN 'CAREFUL BUS'
        WHEN vendor_norm = 'THOMAS BUSES' THEN 'DON THOMAS BUSES'
        ELSE vendor_norm
    END AS vendor_name
FROM cleaned
