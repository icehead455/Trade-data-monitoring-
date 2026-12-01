-- Mirror gap by calendar year: mirror_gap (sql/checks/10_mirror_gap.sql) summed
-- by source, partner, HS6 and year.
--
-- Sums cover only the months where both sides have released data (mirror_gap
-- status <> 'not_comparable'), so my_kg and mirror_kg span the same months.
-- months_compared counts those months (months with trade on at least one side);
-- months_not_comparable counts months with trade where one side is not released.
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
           status <> 'not_comparable' AS comparable,
           my_kg, mirror_kg, my_value_usd, mirror_value_usd
    FROM mirror_gap
),
monthly AS (
    SELECT * FROM base
    UNION ALL
    -- Release status is per reporter and month, so it is the same for every code.
    SELECT mirror_source, partner_code, partner, 'RE_ALL', period,
           bool_and(comparable),
           sum(my_kg), sum(mirror_kg), sum(my_value_usd), sum(mirror_value_usd)
    FROM base
    WHERE hs6 IN ('284610', '284690', '280530', '261220')
    GROUP BY mirror_source, partner_code, partner, period
),
agg AS (
    SELECT
        mirror_source, partner_code, partner, hs6, year(period) AS year,
        count(*) FILTER (WHERE comparable)                                   AS months_compared,
        count(*) FILTER (WHERE NOT comparable)                               AS months_not_comparable,
        count(*) FILTER (WHERE comparable AND my_kg > 0 AND mirror_kg > 0)   AS months_both,
        count(*) FILTER (WHERE comparable AND my_kg > 0 AND mirror_kg = 0)   AS months_only_malaysia,
        count(*) FILTER (WHERE comparable AND my_kg = 0 AND mirror_kg > 0)   AS months_only_mirror,
        sum(my_kg)            FILTER (WHERE comparable)                      AS my_kg,
        sum(mirror_kg)        FILTER (WHERE comparable)                      AS mirror_kg,
        sum(my_value_usd)     FILTER (WHERE comparable)                      AS my_value_usd,
        sum(mirror_value_usd) FILTER (WHERE comparable)                      AS mirror_value_usd
    FROM monthly
    GROUP BY ALL
)
SELECT
    *,
    mirror_kg - my_kg                                          AS gap_kg,
    round(mirror_kg / nullif(my_kg, 0), 4)                     AS mirror_to_my_ratio,
    round(mirror_value_usd / nullif(my_value_usd, 0), 4)       AS mirror_to_my_value_ratio,
    round(my_value_usd / nullif(my_kg, 0), 3)                  AS my_usd_per_kg,
    round(mirror_value_usd / nullif(mirror_kg, 0), 3)          AS mirror_usd_per_kg
FROM agg
ORDER BY mirror_source, partner_code, hs6, year;
