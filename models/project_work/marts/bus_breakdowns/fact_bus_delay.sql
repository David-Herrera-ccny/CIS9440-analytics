-- Fact table for DOE school bus breakdowns and delays
-- Grain: one row per bus breakdown or delay report (breakdown_id = source busbreakdown_id)
-- Measure: students_on_bus

WITH stg_bus AS (
    SELECT * FROM {{ ref('stg_nyc_bus_breakdowns') }}
)

SELECT
    s.breakdown_id,
    s.incident_number,
    s.route_number,
    s.bus_no,

    COALESCE(d.date_key, '-1') AS occurred_date_key,
    COALESCE(b.borough_key, '-1') AS borough_key,
    COALESCE(r.delay_reason_key, '-1') AS delay_reason_key,
    COALESCE(db.delay_band_key, '-1') AS delay_band_key,
    COALESCE(tp.trip_profile_key, '-1') AS trip_profile_key,
    COALESCE(v.bus_vendor_key, '-1') AS bus_vendor_key,
    s.students_on_bus
FROM stg_bus AS s

LEFT JOIN {{ ref('dim_date') }} AS d
    ON d.full_date = DATE(s.occurred_on)
LEFT JOIN {{ ref('dim_borough') }} AS b
    ON b.borough = s.borough
LEFT JOIN {{ ref('dim_delay_reason') }} AS r
    ON r.reason = s.reason_clean
LEFT JOIN {{ ref('dim_delay_band') }} AS db
    ON db.delay_band = s.delay_band
LEFT JOIN {{ ref('dim_bus_vendor') }} AS v
    ON v.vendor_name = s.vendor_name

LEFT JOIN {{ ref('dim_trip_profile') }} AS tp
    ON tp.run_type = COALESCE(s.run_type, 'Unknown')
    AND tp.delay_type_raw = COALESCE(s.incident_type, 'Unknown')
    AND tp.school_age_or_prek = COALESCE(s.school_age_or_prek, 'UNKNOWN')
    AND tp.notified_schools = COALESCE(s.notified_schools, 'Unknown')
    AND tp.notified_parents = COALESCE(s.notified_parents, 'Unknown')
    AND tp.alerted_opt = COALESCE(s.alerted_opt, 'Unknown')