# Data

The `market.db` DuckDB database is generated locally by running the seed script.
It is not committed to this repository.

## How to Generate

```bash
python sql/02_seed_data.py
```

This creates `data/market.db` (~30 MB) with:
- `fact_market_hourly`: 35,064 rows of hourly DAM + IDM prices (2021–2024)
- `dim_calendar`: full calendar dimension with Turkish holidays and seasons
- `dim_weather`: hourly temperature for Istanbul, Ankara, Izmir

## Data Notes

All data is **synthetic** — generated with a realistic stochastic model calibrated to
Turkish DAM market characteristics (mean-reverting prices, annual/daily seasonality, TL inflation trend).

For production use, replace with real ENTSO-E data (see `tr-electricity-price-forecast` repo).
