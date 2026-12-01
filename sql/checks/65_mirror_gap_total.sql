-- Mirror gap over the whole period: mirror_gap_annual (sql/checks/60_mirror_gap_annual.sql)
-- summed over every year, per source, partner and HS6 (RE_ALL included).
-- Same rules as mirror_gap_annual: only months both sides have released count,
-- and tonnage only where both sides filed a weight (months_no_weight months are
-- left out of the kg but kept in the values).
-- first_month / last_month bound the window in which both sides have released
-- data (Comtrade: both reporters released; GACC: months the China CSVs cover).

CREATE OR REPLACE TABLE mirror_gap_total AS
WITH both_released AS (
    SELECT 'comtrade' AS mirror_source, r.reporter_code AS partner_code, r.period
    FROM reporter_periods r
    JOIN reporter_periods my ON my.reporter_code = 458 AND my.period = r.period
    WHERE r.reporter_code IN (SELECT code FROM mirror_partners)
      AND r.period >= (SELECT min(period) FROM comtrade)
    UNION ALL
    SELECT 'gacc', 156, g.period
    FROM gacc_periods g
    JOIN reporter_periods my ON my.reporter_code = 458 AND my.period = g.period
    WHERE g.flow = 'M'
),
win AS (
    SELECT mirror_source, partner_code,
           strftime(min(period), '%Y-%m') AS first_month,
           strftime(max(period), '%Y-%m') AS last_month
    FROM both_released
    GROUP BY ALL
),
agg AS (
    SELECT mirror_source, partner_code, partner, hs6,
           sum(months_compared)       AS months_compared,
           sum(months_not_comparable) AS months_not_comparable,
           sum(months_no_weight)      AS months_no_weight,
           sum(months_both)           AS months_both,
           sum(months_only_malaysia)  AS months_only_malaysia,
           sum(months_only_mirror)    AS months_only_mirror,
           sum(my_kg)                 AS my_kg,
           sum(mirror_kg)             AS mirror_kg,
           sum(my_value_usd)          AS my_value_usd,
           sum(mirror_value_usd)      AS mirror_value_usd
    FROM mirror_gap_annual
    GROUP BY ALL
)
SELECT
    a.mirror_source, a.partner_code, a.partner, a.hs6, w.first_month, w.last_month,
    a.* EXCLUDE (mirror_source, partner_code, partner, hs6),
    a.mirror_kg - a.my_kg                                       AS gap_kg,
    round(a.mirror_kg / nullif(a.my_kg, 0), 4)                  AS mirror_to_my_ratio,
    round(a.mirror_value_usd / nullif(a.my_value_usd, 0), 4)    AS mirror_to_my_value_ratio
FROM agg a
LEFT JOIN win w USING (mirror_source, partner_code)
ORDER BY a.mirror_source, a.partner_code, a.hs6;
