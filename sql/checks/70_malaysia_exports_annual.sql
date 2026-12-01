-- Malaysia's reported exports (Comtrade, reporter 458, flow X) by HS6, year and
-- destination, for every partner, not only the mirror partners.
-- share_of_kg is the partner's share of that HS6 and year's tonnage, summed over
-- partners (World, partner 0, is left out of the sum and the table).
-- months_released says how many months of the year Malaysia has released, so a
-- partial year can be told apart from a full one.

CREATE OR REPLACE TABLE malaysia_exports_annual AS
WITH x AS (
    SELECT hs6, year(period) AS year, partner_code, partner, period, net_wgt_kg, value_usd
    FROM comtrade
    WHERE reporter_code = 458 AND flow = 'X' AND partner_code <> 0
),
released AS (
    SELECT year(period) AS year, count(*) AS months_released
    FROM reporter_periods
    WHERE reporter_code = 458
    GROUP BY ALL
),
agg AS (
    SELECT hs6, year, partner_code, partner,
           partner_code IN (SELECT code FROM mirror_partners) AS is_mirror_partner,
           count(DISTINCT period)  AS months_with_trade,
           sum(net_wgt_kg)         AS kg,
           sum(value_usd)          AS value_usd
    FROM x
    GROUP BY ALL
)
SELECT
    a.hs6, a.year, r.months_released, a.partner_code, a.partner, a.is_mirror_partner,
    a.months_with_trade, a.kg, a.value_usd,
    round(a.value_usd / nullif(a.kg, 0), 3)                                    AS usd_per_kg,
    round(a.kg / nullif(sum(a.kg) OVER (PARTITION BY a.hs6, a.year), 0), 4)    AS share_of_kg,
    row_number() OVER (PARTITION BY a.hs6, a.year ORDER BY a.kg DESC NULLS LAST, a.partner_code)
                                                                               AS rank_by_kg
FROM agg a
LEFT JOIN released r USING (year)
ORDER BY a.hs6, a.year, rank_by_kg;
