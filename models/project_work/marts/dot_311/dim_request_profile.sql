-- Junk dimension for DOT 311 requests
-- Grain: one row per distinct (status, method_of_submission, location_type) combination

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

distinct_profiles AS (
    SELECT DISTINCT
        COALESCE(status, 'UNKNOWN') AS status,
        COALESCE(method_of_submission, 'UNKNOWN') AS method_of_submission,
        COALESCE(location_type, 'Unknown') AS location_type
    FROM stg_311
),

dim_request_profile AS (
    SELECT {{ dbt_utils.generate_surrogate_key(['status', 'method_of_submission', 'location_type'])}} AS request_profile_key,
        status,
        method_of_submission,
        location_type,
        status = 'CLOSED' AS is_closed
    FROM distinct_profiles
),

unknown_row AS (
    SELECT
        '-1' AS request_profile_key,
        'NOT MAPPED' AS status,
        'NOT MAPPED' AS method_of_submission,
        'Not Mapped' AS location_type,
        FALSE AS is_closed
)

SELECT * FROM dim_request_profile
UNION ALL
SELECT * FROM unknown_row