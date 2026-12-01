-- Mirror gap by calendar year: mirror_gap (sql/checks/10_mirror_gap.sql) summed
-- by source, partner, HS6 and year.
--
-- Only months where both sides have released data are summed (mirror_gap status
-- <> 'not_comparable'); months_compared counts them (months with trade on at
-- least one side) and months_not_comparable counts months with trade where one
-- side is not released yet.
--   my_value_usd / mirror_value_usd sum every compared month.
--   my_kg / mirror_kg sum only the compared months where both sides filed a
--   weight: months_no_weight counts the months left out because a row came
--   with a value but no weight. Unit values use the same months as the kg.
--
-- hs6 = 'RE_ALL' sums 284610, 284690, 280530 and 261220 per month, so a shipment
-- the two sides file under different rare earth codes nets out. 253090 is left
-- out of RE_ALL because it is a catch-all for other mineral substances.
--
-- gap_kg = mirror_kg - my_kg. A mirror_to_my_ratio of 1 means the two sides
-- agree. Imports are valued CIF and exports FOB, so mirror_to_my_value_ratio
-- normally sits a little above 1 even when the tonnage agrees.

CREATE OR REPLACE TABLE mirror_gap_annual AS
WITH base AS (
    SELECT mirror_source, partner_code, partner, hs6, period,
           status <> 'not_comparable'                     AS released,
           status = 'no_weight'                           AS no_weight,
           status NOT IN ('not_comparable', 'no_weight')  AS kg_known,
           my_kg, mirror_kg,
           -- In a released month a missing row is zero trade, in value as in kg.
           CASE WHEN status <> 'not_comparable' THEN coalesce(my_value_usd, 0) END     AS my_value_usd,
           CASE WHEN status <> 'not_comparable' THEN coalesce(mirror_value_usd, 0) END AS mirror_value_usd
    FROM mirror_gap
),
monthly AS (
    SELECT mirror_source, partner_code, partner, hs6, period, released, no_weight,
           CASE WHEN kg_known THEN my_kg END             AS my_kg,
           CASE WHEN kg_known THEN mirror_kg END         AS mirror_kg,
           my_value_usd, mirror_value_usd,
           CASE WHEN kg_known THEN my_value_usd END      AS my_value_kg_known,
           CASE WHEN kg_known THEN mirror_value_usd END  AS mirror_value_kg_known
    FROM base
    UNION ALL
    -- Release status is per reporter and month, so it is the same for every code.
    SELECT mirror_source, partner_code, partner, 'RE_ALL', period,
           bool_and(released), bool_or(no_weight),
           sum(my_kg) FILTER (WHERE kg_known), sum(mirror_kg) FILTER (WHERE kg_known),
           sum(my_value_usd), sum(mirror_value_usd),
           sum(my_value_usd) FILTER (WHERE kg_known), sum(mirror_value_usd) FILTER (WHERE kg_known)
    FROM base
    WHERE hs6 IN ('284610', '284690', '280530', '261220')
    GROUP BY mirror_source, partner_code, partner, period
),
agg AS (
    SELECT
        mirror_source, partner_code, partner, hs6, year(period) AS year,
        count(*) FILTER (WHERE released)                                     AS months_compared,
        count(*) FILTER (WHERE NOT released)                                 AS months_not_comparable,
        count(*) FILTER (WHERE released AND no_weight)                       AS months_no_weight,
        count(*) FILTER (WHERE released AND my_kg > 0 AND mirror_kg > 0)     AS months_both,
        count(*) FILTER (WHERE released AND my_kg > 0 AND mirror_kg = 0)     AS months_only_malaysia,
        count(*) FILTER (WHERE released AND my_kg = 0 AND mirror_kg > 0)     AS months_only_mirror,
        sum(my_kg)                 FILTER (WHERE released)                   AS my_kg,
        sum(mirror_kg)             FILTER (WHERE released)                   AS mirror_kg,
        sum(my_value_usd)          FILTER (WHERE released)                   AS my_value_usd,
        sum(mirror_value_usd)      FILTER (WHERE released)                   AS mirror_value_usd,
        sum(my_value_kg_known)     FILTER (WHERE released)                   AS my_value_kg_known,
        sum(mirror_value_kg_known) FILTER (WHERE released)                   AS mirror_value_kg_known
    FROM monthly
    GROUP BY ALL
)
SELECT
    * EXCLUDE (my_value_kg_known, mirror_value_kg_known),
    mirror_kg - my_kg                                               AS gap_kg,
    round(mirror_kg / nullif(my_kg, 0), 4)                          AS mirror_to_my_ratio,
    round(mirror_value_usd / nullif(my_value_usd, 0), 4)            AS mirror_to_my_value_ratio,
    round(my_value_kg_known / nullif(my_kg, 0), 3)                  AS my_usd_per_kg,
    round(mirror_value_kg_known / nullif(mirror_kg, 0), 3)          AS mirror_usd_per_kg
FROM agg
ORDER BY mirror_source, partner_code, hs6, year;
