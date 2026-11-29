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
),

-- Days with at least one bus report, used to derive is_school_day
bus_days AS (
    SELECT DISTINCT CAST(occurred_on AS DATE) AS bus_date
    FROM stg_second 
    WHERE occurred_on IS NOT NULL
),

-- Date dimension with NYC fiscal year, Jul 1 - Jun 30, diff from federal 
date_dimension AS (

    SELECT {{ dbt_utils.generate_surrogate_key(['d.full_date']) }} AS date_key,
        d.full_date,
        CAST(FORMAT_DATE('%Y%m%d', d.full_date) AS INT64) AS date_int, --readable YYYYMMDD
        EXTRACT(YEAR FROM d.full_date) AS year, 
        EXTRACT(QUARTER FROM d.full_date) AS quarter, 
        EXTRACT(MONTH FROM d.full_date) AS month, 
        FORMAT_DATE('%B', d.full_date) AS month_name, 
        FORMAT_DATE('%Y-%m', d.full_date) AS year_month, -- builds the borough-month
        EXTRACT(DAY FROM d.full_date) AS day_of_month, 
        EXTRACT(DAYOFWEEK FROM d.full_date) AS day_of_week, 
        FORMAT_DATE('%A', d.full_date) AS weekday_name, 
        EXTRACT(DAYOFWEEK FROM d.full_date) IN (1, 7) AS is_weekend,
        CASE 
            WHEN EXTRACT(MONTH FROM d.full_date) >= 7 THEN EXTRACT(YEAR FROM d.full_date) + 1 
            ELSE EXTRACT(YEAR FROM d.full_date) 
        END AS fiscal_year,

        -- NYC school year: Sep - Aug, same format as the bus source '2019-2020'
        CASE
            WHEN EXTRACT(MONTH FROM d.full_date) >= 9
                THEN CONCAT(CAST(EXTRACT(YEAR FROM d.full_date) AS STRING), '-', CAST(EXTRACT(YEAR FROM d.full_date) + 1 AS STRING))
            ELSE CONCAT(CAST(EXTRACT(YEAR FROM d.full_date) - 1 AS STRING), '-', CAST(EXTRACT(YEAR FROM d.full_date) AS STRING)) 
        END AS school_year,

        -- School day: a weekday with at least one bus report
        (EXTRACT(DAYOFWEEK FROM d.full_date) NOT IN (1, 7) AND b.bus_date IS NOT NULL) AS is_school_day,
        -- Regular school year; Excludes summer-session days
        EXTRACT(MONTH FROM d.full_date) NOT IN (7, 8) AS is_regular_school_year 
    FROM all_dates AS d
    LEFT JOIN bus_days AS b
        ON d.full_date = b.bus_date
),

-- Null placeholder row: to handle NULL values. 
-- Building fact tables should COALESCE a null source date to this key 
-- Keeps all fact and date_dim joins INNER JOINs safely 
-- Kimball convention to be explicit. (More to come on this)

null_placeholder AS (
SELECT 
    '-1' AS date_key, 
    CAST(NULL AS DATE) AS full_date, 
    CAST(NULL AS INT64) AS date_int,
    CAST(NULL AS INT64) AS year, 
    CAST(NULL AS INT64) AS quarter, 
    CAST(NULL AS INT64) AS month, 
    CAST(NULL AS STRING) AS month_name,
    CAST(NULL AS STRING) AS year_month, 
    CAST(NULL AS INT64) AS day_of_month, 
    CAST(NULL AS INT64) AS day_of_week, 
    CAST(NULL AS STRING) AS weekday_name, 
    CAST(NULL AS BOOLEAN) AS is_weekend, 
    CAST(NULL AS INT64) AS fiscal_year,
    CAST(NULL AS STRING) AS school_year,
    CAST(NULL AS BOOLEAN) AS is_school_day,
    CAST(NULL AS BOOLEAN) AS is_regular_school_year
)

-- make sure BQ knows the col types
SELECT * FROM date_dimension 
UNION ALL 
SELECT * FROM null_placeholder