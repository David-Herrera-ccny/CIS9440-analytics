-- Delay-length band dimension for DOE bus breakdowns/delays
-- Grain: one row per delay band

WITH bands as (
    SELECT * FROM UNNEST([
        STRUCT('0-15' AS delay_band, 1 AS band_order, FALSE AS is_long_delay),
        STRUCT('16-30', 2, FALSE),
        STRUCT('31-45', 3, FALSE),
        STRUCT('46-60', 4, TRUE),
        STRUCT('61-90', 5, TRUE),
        STRUCT('90+', 6, TRUE)
    ])
)

SELECT {{ dbt_utils.generate_surrogate_key(['delay_band']) }} AS delay_band_key,
    delay_band, band_order, is_long_delay
FROM bands
UNION ALL
SELECT '-1', 'Unknown', 99, FALSE