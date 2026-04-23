"""
02_seed_data.py
===============
Seed the DuckDB database with 4+ years of synthetic Turkish market data.

Generates:
  - fact_market_hourly : DAM prices + IDM prices (simulated with realistic spread)
  - dim_calendar       : full calendar dimension
  - dim_weather        : hourly temperature for Istanbul, Ankara, Izmir

Run from repo root:
    python sql/02_seed_data.py

Output: data/market.db (DuckDB file)
"""

from pathlib import Path
import sys
import numpy as np
import pandas as pd
import duckdb

ROOT = Path(__file__).parent.parent
DB_PATH = ROOT / "data" / "market.db"
SCHEMA_PATH = ROOT / "sql" / "01_schema.sql"

np.random.seed(42)

START = "2021-01-01"
END   = "2024-12-31 23:00"


# ─── Synthetic price generation ───────────────────────────────────────────────

def generate_dam_prices(idx: pd.DatetimeIndex) -> np.ndarray:
    """
    Realistic synthetic Turkish DAM prices (TL/MWh).

    Components:
    - Long-term trend: ~3× growth 2021→2024 (TL inflation)
    - Annual seasonality: summer/winter peaks
    - Weekly pattern: weekdays > weekends (~10% premium)
    - Daily pattern: morning ramp + evening peak
    - Mean-reverting noise
    """
    n = len(idx)
    hour = idx.hour.values
    dow  = idx.dayofweek.values
    doy  = idx.dayofyear.values
    year_frac = (idx.year.values - 2021) + doy / 365

    base = 800 + 600 * year_frac  # grows 800→2600 TL/MWh over 4 years

    # Annual seasonality (summer peak + smaller winter peak)
    seasonal = (
        120 * np.sin(2 * np.pi * doy / 365 - np.pi / 3) +   # summer
         60 * np.sin(4 * np.pi * doy / 365)                  # winter secondary
    )

    # Daily shape: ramp up 07–09, peak 18–21, low 02–05
    daily = (
        80 * np.sin(np.pi * (hour - 4) / 18) +
        40 * np.sin(2 * np.pi * (hour - 17) / 12)
    )
    daily = np.where((hour >= 8) & (hour <= 20), daily + 50, daily - 20)

    # Weekend discount
    weekend = np.where(dow >= 5, -0.10, 0.0)

    # Mean-reverting noise
    shocks = np.random.normal(0, 1, n)
    rw = np.cumsum(shocks) * 0.3
    rw -= np.convolve(rw, np.ones(168) / 168, mode="same")

    prices = base * (1 + weekend) + seasonal + daily + rw
    return np.clip(prices, 200, None).round(2)


def generate_idm_prices(dam: np.ndarray, idx: pd.DatetimeIndex) -> np.ndarray:
    """
    IDM prices = DAM ± stochastic premium.

    Peak hours: IDM typically +15–35 TL/MWh above DAM (intraday liquidity premium)
    Off-peak:   IDM ≈ DAM ± small noise
    """
    hour = idx.hour.values
    n = len(dam)
    noise = np.random.normal(0, 15, n)
    peak_premium = np.where((hour >= 8) & (hour <= 20), np.random.uniform(15, 35, n), 0)
    return np.clip(dam + peak_premium + noise, 100, None).round(2)


def generate_weather(idx: pd.DatetimeIndex) -> pd.DataFrame:
    """Hourly temperature for 3 cities."""
    cities = {
        "istanbul": (14.0, 1),
        "ankara":   (11.0, 2),
        "izmir":    (17.0, 3),
    }
    frames = []
    n = len(idx)
    doy = idx.dayofyear.values
    hour = idx.hour.values
    for city, (base, seed) in cities.items():
        rng = np.random.default_rng(seed)
        seasonal = -14 * np.cos(2 * np.pi * doy / 365)
        diurnal  =   6 * np.sin(np.pi * (hour - 6) / 12)
        noise    = rng.normal(0, 1.5, n)
        temp = base + seasonal + diurnal + noise
        frames.append(pd.DataFrame({"ts": idx, "city": city, "temp_c": temp.round(2)}))
    return pd.concat(frames, ignore_index=True)


def build_calendar(idx: pd.DatetimeIndex) -> pd.DataFrame:
    """Build dim_calendar for the given DatetimeIndex."""
    HOLIDAYS = {(1,1),(4,23),(5,1),(5,19),(7,15),(8,30),(10,29)}
    SEASON_MAP = {12:"winter",1:"winter",2:"winter",3:"spring",4:"spring",5:"spring",
                  6:"summer",7:"summer",8:"summer",9:"autumn",10:"autumn",11:"autumn"}
    return pd.DataFrame({
        "ts":          idx,
        "date":        idx.date,
        "year":        idx.year,
        "month":       idx.month,
        "day":         idx.day,
        "hour":        idx.hour,
        "day_of_week": idx.dayofweek,
        "is_weekend":  idx.dayofweek >= 5,
        "is_holiday":  [(m, d) in HOLIDAYS for m, d in zip(idx.month, idx.day)],
        "season":      [SEASON_MAP[m] for m in idx.month],
    })


# ─── Main ─────────────────────────────────────────────────────────────────────

def main():
    DB_PATH.parent.mkdir(exist_ok=True)
    if DB_PATH.exists():
        DB_PATH.unlink()

    print(f"Creating database: {DB_PATH}")
    con = duckdb.connect(str(DB_PATH))

    # Apply schema
    with open(SCHEMA_PATH) as f:
        con.execute(f.read())
    print("Schema applied.")

    idx = pd.date_range(START, END, freq="h")
    print(f"Generating {len(idx):,} hourly observations ({START} to {END})...")

    dam = generate_dam_prices(idx)
    idm = generate_idm_prices(dam, idx)

    fact = pd.DataFrame({"ts": idx, "dam_price_try_mwh": dam, "idm_price_try_mwh": idm})
    cal  = build_calendar(idx)
    weather = generate_weather(idx)

    con.execute("INSERT INTO fact_market_hourly SELECT * FROM fact")
    con.execute("INSERT INTO dim_calendar SELECT * FROM cal")
    con.execute("INSERT INTO dim_weather SELECT * FROM weather")

    # Sanity check
    print("\n=== Row Counts ===")
    for table in ["fact_market_hourly", "dim_calendar", "dim_weather"]:
        cnt = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        print(f"  {table:30s} {cnt:>8,}")

    print("\n=== Price Ranges ===")
    stats = con.execute("""
        SELECT
            MIN(dam_price_try_mwh)  AS dam_min,
            MAX(dam_price_try_mwh)  AS dam_max,
            AVG(dam_price_try_mwh)  AS dam_avg,
            MIN(idm_price_try_mwh)  AS idm_min,
            MAX(idm_price_try_mwh)  AS idm_max
        FROM fact_market_hourly
    """).fetchdf()
    print(stats.round(1).to_string(index=False))

    con.close()
    print(f"\nDatabase ready: {str(DB_PATH)}")


if __name__ == "__main__":
    main()
