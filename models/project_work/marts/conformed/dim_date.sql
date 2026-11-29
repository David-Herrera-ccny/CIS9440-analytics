-- Date dimension shared by DOT 311 service requests and DOE bus breakdowns/delays

-- Build initial CTEs for Jinja syntax to make refs to staging models easier 
WITH stg_311 AS ( SELECT * FROM {{ ref('stg_nyc_311_dot') }} 
),

stg_second AS ( SELECT * FROM {{ ref('stg_nyc_bus_breakdowns') }}
),

-- Union every date used by either source 
all_dates AS (

    -- 311 service requests: dates in created_date in 311 data 
    SELECT DISTINCT CAST(created_date AS DATE) AS full_date 
    FROM stg_311 
    WHERE created_date IS NOT NULL

    UNION DISTINCT

    -- 311 service requests: dates in closed_date in 311 data 
    SELECT DISTINCT CAST(closed_date AS DATE) AS full_date 
    FROM stg_311 
    WHERE closed_date IS NOT NULL

    UNION DISTINCT

    -- Bus Breakdowns: date the breakdown/delay occurred
    SELECT DISTINCT CAST(occurred_on AS DATE) AS full_date 
    FROM stg_second
    WHERE occurred_on IS NOT NULL

    UNION DISTINCT

    -- Bus Breakdowns: date the incident was entered into the system
    SELECT DISTINCT CAST(created_on AS DATE) AS full_date 
    FROM stg_second 
    WHERE created_on IS NOT NULL
    ),

-- Date dimension with NYC fiscal year, Jul 1 - Jun 30, diff from federal 
date_dimension AS (

    SELECT {{ dbt_utils.generate_surrogate_key(['full_date']) }} AS date_key,
        full_date,
        EXTRACT(YEAR FROM full_date) AS year, 
        EXTRACT(QUARTER FROM full_date) AS quarter, 
        EXTRACT(MONTH FROM full_date) AS month, 
        FORMAT_DATE('%B', full_date) AS month_name, 
        EXTRACT(DAY FROM full_date) AS day_of_month, 
        EXTRACT(DAYOFWEEK FROM full_date) AS day_of_week, 
        FORMAT_DATE('%A', full_date) AS weekday_name, 
        EXTRACT(DAYOFWEEK FROM full_date) IN (1, 7) AS is_weekend,
        CASE 
            WHEN EXTRACT(MONTH FROM full_date) >= 7 THEN EXTRACT(YEAR FROM full_date) + 1 
            ELSE EXTRACT(YEAR FROM full_date) 
        END AS fiscal_year
    FROM all_dates
),

-- Null placeholder row: to handle NULL values. 
-- Building fact tables should COALESCE a null source date to this key 
-- Keeps all fact and date_dim joins INNER JOINs safely 
-- Kimball convention to be explicit. (More to come on this)

null_placeholder AS (
SELECT 
    '-1' AS date_key, 
    CAST(NULL AS DATE) AS full_date, 
    CAST(NULL AS INT64) AS year, 
    CAST(NULL AS INT64) AS quarter, 
    CAST(NULL AS INT64) AS month, 
    CAST(NULL AS STRING) AS month_name, 
    CAST(NULL AS INT64) AS day_of_month, 
    CAST(NULL AS INT64) AS day_of_week, 
    CAST(NULL AS STRING) AS weekday_name, 
    CAST(NULL AS BOOLEAN) AS is_weekend, 
    CAST(NULL AS INT64) AS fiscal_year 
)

-- make sure BQ knows the col types
SELECT * FROM date_dimension 
UNION ALL 
SELECT * FROM null_placeholder