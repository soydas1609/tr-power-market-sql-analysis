-- ============================================
-- Q05: Rolling Weather–Price Correlation
-- ============================================
-- BUSINESS CONTEXT:
-- Temperature is the most important exogenous driver of electricity demand.
-- The correlation between temperature and price is not constant:
--   - Summer: very high (cooling load, AC saturation)
--   - Spring/Autumn: near zero (mild weather, demand uncorrelated)
--   - Extreme cold snaps: sudden high correlation
-- Understanding when weather predicts price lets dispatch teams know
-- how much weight to give the weather forecast.
--
-- QUESTION: How does the 30-day rolling correlation between Istanbul
--           temperature and DAM price change over the year?
--
-- DEMONSTRATES: Manual rolling Pearson correlation using window functions
--               (CORR aggregate + OVER clause)
-- ============================================

WITH price_weather AS (
    SELECT
        f.ts,
        f.dam_price_try_mwh             AS price,
        w.temp_c                         AS temp,
        c.year,
        c.month,
        c.day_of_week
    FROM fact_market_hourly f
    JOIN dim_calendar        c ON f.ts = c.ts
    JOIN dim_weather          w ON f.ts = w.ts AND w.city = 'istanbul'
    WHERE f.dam_price_try_mwh IS NOT NULL
      AND w.temp_c IS NOT NULL
),

rolling_corr AS (
    SELECT
        ts,
        price,
        temp,
        year,
        month,

        -- Rolling 30-day Pearson correlation (DuckDB supports CORR as window)
        ROUND(
            CORR(price, temp) OVER (
                ORDER BY ts
                ROWS BETWEEN 719 PRECEDING AND CURRENT ROW
            ),
        4) AS corr_30d,

        -- Rolling means for context
        ROUND(AVG(price) OVER (ORDER BY ts ROWS BETWEEN 719 PRECEDING AND CURRENT ROW), 2)
            AS rolling_avg_price,
        ROUND(AVG(temp)  OVER (ORDER BY ts ROWS BETWEEN 719 PRECEDING AND CURRENT ROW), 2)
            AS rolling_avg_temp
    FROM price_weather
)

SELECT
    ts,
    price,
    temp,
    year,
    month,
    corr_30d,
    rolling_avg_price,
    rolling_avg_temp,
    CASE
        WHEN ABS(corr_30d) >= 0.6 THEN 'strong'
        WHEN ABS(corr_30d) >= 0.3 THEN 'moderate'
        ELSE                           'weak'
    END AS correlation_strength,
    CASE
        WHEN corr_30d > 0 THEN 'positive'
        WHEN corr_30d < 0 THEN 'negative'
        ELSE                   'neutral'
    END AS correlation_direction
FROM rolling_corr
WHERE corr_30d IS NOT NULL
ORDER BY ts;
