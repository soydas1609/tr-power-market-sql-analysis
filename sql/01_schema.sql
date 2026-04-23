-- ============================================================
-- 01_schema.sql — DuckDB schema for Turkish Power Market
-- ============================================================
-- Three-table design:
--   fact_market_hourly : hourly DAM + IDM prices (fact table)
--   dim_calendar       : date dimension with market calendar flags
--   dim_weather        : hourly temperature for 3 Turkish cities
-- ============================================================

-- Drop if exists (idempotent)
DROP TABLE IF EXISTS fact_market_hourly;
DROP TABLE IF EXISTS dim_calendar;
DROP TABLE IF EXISTS dim_weather;

-- Fact table: hourly market observations
CREATE TABLE fact_market_hourly (
    ts                  TIMESTAMP PRIMARY KEY,
    dam_price_try_mwh   DECIMAL(10,2),
    idm_price_try_mwh   DECIMAL(10,2)
);

-- Dimension: calendar
CREATE TABLE dim_calendar (
    ts          TIMESTAMP PRIMARY KEY,
    date        DATE,
    year        INT,
    month       INT,
    day         INT,
    hour        INT,
    day_of_week INT,       -- 0=Monday, 6=Sunday
    is_weekend  BOOLEAN,
    is_holiday  BOOLEAN,
    season      VARCHAR(10)  -- 'winter','spring','summer','autumn'
);

-- Dimension: weather (Istanbul, Ankara, Izmir)
CREATE TABLE dim_weather (
    ts      TIMESTAMP,
    city    VARCHAR(30),
    temp_c  DECIMAL(5,2),
    PRIMARY KEY (ts, city)
);

-- Indexes for common query patterns
CREATE INDEX IF NOT EXISTS idx_market_ts    ON fact_market_hourly(ts);
CREATE INDEX IF NOT EXISTS idx_calendar_ts  ON dim_calendar(ts);
CREATE INDEX IF NOT EXISTS idx_weather_city ON dim_weather(city, ts);
