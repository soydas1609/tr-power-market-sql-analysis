-- ============================================
-- Q02: Rolling 30-Day Price Volatility
-- ============================================
-- BUSINESS CONTEXT:
-- Volatility is the primary input to options pricing, VaR calculations,
-- and risk-limit frameworks. A sharp volatility spike often precedes
-- P&L stress events. Portfolio risk teams monitor rolling 30-day
-- realized volatility to detect regime changes before they hit.
--
-- QUESTION: How has DAM price volatility evolved over the observation period?
--
-- METHODOLOGY:
--   Rolling window = 720 hours (≈ 30 days)
--   Metric: STDDEV_SAMP over a trailing window of 720 hourly prices
--   This demonstrates WINDOW FUNCTION with ROWS frame specification.
-- ============================================

SELECT
    f.ts,
    f.dam_price_try_mwh,

    -- 7-day rolling std (168h) for short-term volatility
    ROUND(
        STDDEV_SAMP(f.dam_price_try_mwh)
        OVER (
            ORDER BY f.ts
            ROWS BETWEEN 167 PRECEDING AND CURRENT ROW
        ),
    2) AS rolling_std_168h,

    -- 30-day rolling std (720h) for regime-level volatility
    ROUND(
        STDDEV_SAMP(f.dam_price_try_mwh)
        OVER (
            ORDER BY f.ts
            ROWS BETWEEN 719 PRECEDING AND CURRENT ROW
        ),
    2) AS rolling_std_720h,

    -- Rolling 30-day mean (for context)
    ROUND(
        AVG(f.dam_price_try_mwh)
        OVER (
            ORDER BY f.ts
            ROWS BETWEEN 719 PRECEDING AND CURRENT ROW
        ),
    2) AS rolling_mean_720h,

    -- Coefficient of variation (normalized volatility)
    ROUND(
        STDDEV_SAMP(f.dam_price_try_mwh)
        OVER (ORDER BY f.ts ROWS BETWEEN 719 PRECEDING AND CURRENT ROW)
        /
        NULLIF(AVG(f.dam_price_try_mwh)
        OVER (ORDER BY f.ts ROWS BETWEEN 719 PRECEDING AND CURRENT ROW), 0)
        * 100,
    2) AS coeff_of_variation_pct

FROM fact_market_hourly f
ORDER BY f.ts;
