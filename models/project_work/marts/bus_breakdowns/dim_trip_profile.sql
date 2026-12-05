-- Junk dimension for DOE bus breakdowns/delays
-- Grain: one row per distinct combination of run type, incident type, 
--        school age/prek, and the three notification flags

WITH stg_bus AS (
    SELECT * FROM {{ ref('stg_nyc_bus_breakdowns') }}
),

distinct_profiles AS (
    SELECT DISTINCT
        COALESCE(run_type, 'Unknown') AS run_type,
        COALESCE(incident_type, 'UNKNOWN') AS delay_type_raw,
        COALESCE(school_age_or_prek, 'Unknown') AS school_age_or_prek,
        COALESCE(notified_schools, 'Unknown') AS notified_schools,
        COALESCE(notified_parents, 'Unknown') AS notified_parents,
        COALESCE(alerted_opt, 'Unknown') AS alerted_opt
    FROM stg_bus
),

dim_trip_profile AS (
    SELECT {{ dbt_utils.generate_surrogate_key([
                'run_type', 'delay_type_raw', 'school_age_or_prek',
                'notified_schools', 'notified_parents', 'alerted_opt']) }} AS trip_profile_key,
        run_type,
        delay_type_raw,
        CASE WHEN delay_type_raw = 'BUSDELAY' THEN 'RUNNING LATE' ELSE delay_type_raw END AS delay_type,
        school_age_or_prek,
        notified_schools,
        notified_parents,
        alerted_opt
    FROM distinct_profiles 
),

unknown_row AS (
    SELECT 
        '-1' AS trip_profile_key, 
        'Not Mapped' AS run_type,
        'NOT MAPPED' AS delay_type_raw, 
        'NOT MAPPED' AS delay_type,
        'Not Mapped' AS school_age_or_prek, 
        'Not Mapped' AS notified_schools, 
        'Not Mapped' AS notified_parents, 
        'Not Mapped' AS alerted_opt
)

SELECT * FROM dim_trip_profile
UNION ALL
SELECT * FROM unknown_row