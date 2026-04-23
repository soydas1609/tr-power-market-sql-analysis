-- ============================================
-- Q04: Monthly Hour-of-Day Price Ranking
-- ============================================
-- BUSINESS CONTEXT:
-- Knowing which hours are most expensive each month is essential for:
--   - Scheduling flexible industrial loads (demand response)
--   - Optimizing battery charge/discharge cycles
--   - Targeting peak shaving efforts
-- The ranking changes seasonally: winter evenings dominate in Jan–Feb,
-- summer afternoons dominate in Jul–Aug.
--
-- QUESTION: What are the top-5 most expensive hours per month,
--           and how does the ranking shift across the year?
--
-- DEMONSTRATES: RANK() OVER (PARTITION BY ... ORDER BY ...) with CTE chaining
-- ============================================

WITH hourly_averages AS (
    SELECT
        c.year,
        c.month,
        c.hour,
        ROUND(AVG(f.dam_price_try_mwh), 2)  AS avg_price,
        COUNT(*)                             AS obs_count
    FROM fact_market_hourly f
    JOIN dim_calendar        c ON f.ts = c.ts
    WHERE f.dam_price_try_mwh IS NOT NULL
    GROUP BY c.year, c.month, c.hour
),

ranked AS (
    SELECT
        year,
        month,
        hour,
        avg_price,
        obs_count,
        RANK() OVER (
            PARTITION BY year, month
            ORDER BY avg_price DESC
        ) AS price_rank,
        RANK() OVER (
            PARTITION BY year, month
            ORDER BY avg_price ASC
        ) AS cheapest_rank
    FROM hourly_averages
)

SELECT
    year,
    month,
    hour,
    avg_price,
    price_rank,
    obs_count,
    -- Flag the peak hour for easy identification
    CASE WHEN price_rank = 1 THEN 'MOST EXPENSIVE' ELSE '' END AS highlight
FROM ranked
WHERE price_rank <= 5
ORDER BY year, month, price_rank;
