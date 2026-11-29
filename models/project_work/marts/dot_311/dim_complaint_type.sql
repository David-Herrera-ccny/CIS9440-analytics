-- Complaint type dimension for DOT 311 service requests
-- Grain: one row per distinct (complaint_type, descriptor, issue_detail) combination
-- issue_detail = descriptor_2 from the 311 data


WITH stg_311 AS ( 
    SELECT * FROM {{ ref('stg_nyc_311_dot') }} 
),

distinct_complaint_types AS ( 
    SELECT DISTINCT 
        complaint_type,
        descriptor,
        descriptor_2 AS issue_detail 
    FROM stg_311 
    WHERE complaint_type IS NOT NULL 
),

enriched AS ( 
    SELECT 
        complaint_type, 
        descriptor, 
        issue_detail,

        -- Traffic-related = these 3 complaint types
        complaint_type IN ('Traffic Signal Condition', 'Street Condition', 'Highway Condition')
            AS is_traffic_related,

        -- Derived grouping of descriptors; order matters, case-insensitive
        CASE
            WHEN complaint_type = 'Traffic Signal Condition' THEN 'Signal'
            
            WHEN LOWER(descriptor) LIKE '%pothole%'
              OR LOWER(descriptor) LIKE '%cave-in%'
              OR LOWER(descriptor) LIKE '%crack%'
              OR LOWER(descriptor) LIKE '%pitted%'
              OR LOWER(descriptor) LIKE '%rough%'
              OR LOWER(descriptor) LIKE '%failed street repair%'
              OR LOWER(descriptor) LIKE '%plate%'
              OR LOWER(descriptor) LIKE '%hardware%'
              OR LOWER(descriptor) LIKE '%depression%'
              OR LOWER(descriptor) LIKE '%hummock%'
              OR LOWER(descriptor) LIKE '%maintenance cover%'
              OR LOWER(descriptor) LIKE '%strip paving%'
              OR LOWER(descriptor) LIKE '%wear % tear%'
              OR LOWER(descriptor) LIKE '%general bad condition%'
              OR LOWER(descriptor) LIKE '%dumpster - causing damage%'
              OR LOWER(descriptor) LIKE '%street cut%'
              OR LOWER(descriptor) LIKE '%defective%' THEN 'Pavement'

            WHEN LOWER(descriptor) LIKE '%line%'
              OR LOWER(descriptor) LIKE '%marking%'
              OR LOWER(descriptor) LIKE '%paint%' THEN 'Markings'

            WHEN LOWER(descriptor) LIKE '%guard rail%'
              OR LOWER(descriptor) LIKE '%crash cushion%'
              OR LOWER(descriptor) LIKE '%barrier%'
              OR LOWER(descriptor) LIKE '%guide rail%'
              OR LOWER(descriptor) LIKE '%fence%' THEN 'Barrier/Safety'

            WHEN LOWER(descriptor) LIKE '%construction%'
              OR LOWER(descriptor) LIKE '%worksite%' THEN 'Construction'

            WHEN LOWER(descriptor) LIKE '%litter%'
              OR LOWER(descriptor) LIKE '%graffiti%'
              OR LOWER(descriptor) LIKE '%dead animal%'
              OR LOWER(descriptor) LIKE '%grass%'
              OR LOWER(descriptor) LIKE '% tree%'
              OR LOWER(descriptor) LIKE '%defacement%'
              OR LOWER(descriptor) LIKE '%debris%' THEN 'Non-roadway' 

            ELSE 'Other'

        END AS issue_category
    FROM distinct_complaint_types 
),

dim_complaint_type AS ( 
    SELECT 
        {{ dbt_utils.generate_surrogate_key([ 
            'complaint_type', 'descriptor', 'issue_detail'
        ]) }} AS complaint_type_key,
        complaint_type, 
        descriptor, 
        issue_detail,
        is_traffic_related,
        issue_category
    FROM enriched 
),

unknown_row AS (
    SELECT
        '-1' AS complaint_type_key,
        'Unknown' AS complaint_type,
        CAST(NULL AS STRING) AS descriptor,
        CAST(NULL AS STRING) AS issue_detail,
        FALSE AS is_traffic_related,
        'Unknown' AS issue_category
)

SELECT * FROM dim_complaint_type
UNION ALL
SELECT * FROM unknown_row