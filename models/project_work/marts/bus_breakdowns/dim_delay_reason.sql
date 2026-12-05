-- Delay reason dimension for DOE bus breakdowns/delays
-- Grain: one row per cleaned reason

WITH reasons AS (
    SELECT DISTINCT reason_clean AS reason
    FROM {{ ref('stg_nyc_bus_breakdowns') }}
    WHERE reason_clean IS NOT NULL
)

SELECT {{ dbt_utils.generate_surrogate_key(['reason']) }} AS delay_reason_key,
    reason,
    reason = 'Heavy Traffic' AS is_traffic_caaused,
    CASE
        WHEN reason IN ('Mechanical Problem', "Won't Start", 'Flat Tire', 'Smoke Detected', 'Accident') THEN 'Vehicle'
        WHEN reason IN ('Heavy Traffic', 'Weather Conditions') THEN 'External'
        WHEN reason IN ('Problem Run', 'Late Return from Field Trip', 'Delayed by School', 'Employee Call-Out') THEN 'Operational'
        ELSE 'Other'
    END AS reason_category
FROM reasons
UNION ALL
SELECT '-1', 'Unknown', FALSE, 'Unknown'