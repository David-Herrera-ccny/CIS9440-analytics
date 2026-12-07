-- Fact table for DOT 311 service requests
-- Grain: one row per DOT 311 service request (unique_key, renamed request_id in staging)
-- Holds ALL DOT requests
-- Measure: days_to_close (NULL when not closed)

WITH stg_311 AS(
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
)

SELECT
    s.request_id,
    COALESCE(dc.date_key, '-1') AS created_date_key,
    COALESCE(dcl.date_key, '-1') AS closed_date_key,
    COALESCE(b.borough_key, '-1') AS borough_key,
    COALESCE(ct.complaint_type_key, '-1') AS complaint_type_key,
    COALESCE(rp.request_profile_key, '-1') AS request_profile_key,
    DATE_DIFF(DATE(s.closed_date), DATE(s.created_date), DAY) AS days_to_close
FROM stg_311 AS s

LEFT JOIN {{ ref('dim_date') }} AS dc
    ON dc.full_date = DATE(s.created_date)
LEFT JOIN {{ ref('dim_date') }} as dcl
    ON dcl.full_date = DATE(s.closed_date)

LEFT JOIN {{ ref('dim_borough') }} AS b
    ON b.borough = s.borough

-- Descriptor and issue_detail can be NULL; IS NOT DISTINCT FROM treats NULL = NULL as a match
LEFT JOIN {{ ref('dim_complaint_type') }} AS ct
    ON ct.complaint_type = s.complaint_type
    AND ct.descriptor IS NOT DISTINCT FROM s.descriptor
    AND ct.issue_detail IS NOT DISTINCT FROM s.descriptor_2

-- Same COALESCE values the dimension used when building its keys
LEFT JOIN {{ ref('dim_request_profile') }} AS rp
    ON rp.status = COALESCE(s.status, 'UNKNOWN')
    AND rp.method_of_submission = COALESCE(s.method_of_submission, 'UNKNOWN')
    AND rp.location_type = COALESCE(s.location_type, 'Unknown')