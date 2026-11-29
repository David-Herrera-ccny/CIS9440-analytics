-- Conformed borough dimension shared by DOT 311 requests and DOE bus breakdowns/delays
-- Borough is the only geography both sources share (bus data has no zip)
-- Title case matches both staging models, so facts join on borough directly

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

stg_second AS (
    SELECT * FROM {{ ref('stg_nyc_bus_breakdowns') }}
),

-- Only the 5 boroughs; 'UNKNOWN OR CITYWIDE' maps to -1
all_boroughs AS (
    SELECT DISTINCT borough
    FROM stg_311
    WHERE borough IN ('Manhattan', 'Bronx', 'Brooklyn', 'Queens', 'Staten Island')

    UNION DISTINCT

    SELECT DISTINCT borough
    FROM stg_second
    WHERE borough IN ('Manhattan', 'Bronx', 'Brooklyn', 'Queens', 'Staten Island')
),

borough_dimension AS (
    SELECT {{ dbt_utils.generate_surrogate_key(['borough']) }} AS borough_key,
    borough
    FROM all_boroughs
),

--Unknown row: facts COALESCE unmatches boroughs to this ket so joins stay INNER
unknown_row AS (
    SELECT
        '-1' AS borough_key,
        'Unknown' AS borough
)

SELECT * FROM borough_dimension
UNION ALL
SELECT * FROM unknown_row
