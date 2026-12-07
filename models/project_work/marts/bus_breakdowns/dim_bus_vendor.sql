-- Bus vendor dimension for DOE bus breakdowns/delays
-- Grain: one row per normalized bus company (vendor_name from staging)

WITH vendors AS (
    SELECT DISTINCT vendor_name
    FROM {{ ref('stg_nyc_bus_breakdowns') }}
    WHERE vendor_name IS NOT NULL
)

SELECT {{ dbt_utils.generate_surrogate_key(['vendor_name']) }} AS bus_vendor_key,
    vendor_name
FROM vendors
UNION ALL
SELECT '-1' AS bus_vendor_key, 'Unknown' AS vendor_name