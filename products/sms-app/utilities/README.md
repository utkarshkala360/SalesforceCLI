# SMS App · Utilities

Add-ons we build around the SMS App package (`tdc_tsw`) with our own fields and flows. They aren't part of the package. Each use case has its own folder with a README (what it does and its status), KB files, and the reference metadata it came from.

| Use case | Folder | What it does | Status |
| --- | --- | --- | --- |
| Smart Retry + Utility Fallback | [`smart-retry-utility-fallback/`](smart-retry-utility-fallback/README.md) | Retries WhatsApp marketing templates that Meta blocks with error **131049**. If the retry also fails, it sends a **utility** template. When the customer replies, it re-sends the original marketing template. | v2 active in `--dev-utkarsh--` since 2026-12-18; 8 settings and own reports since 2026-12-21. Retry seen working on real failures; fallback and re-send not yet tested end to end. |

## Adding a use case

1. Create `utilities/<use-case>/` with a `README.md`: what it does, its status, where it runs, and a table of its files.
2. Put the metadata you read under `reference/`, copied as retrieved. It's for reading only. Deploy from `customers/<customer>/`.
3. List every setting that is hardcoded and should be configurable, and every clash with `critical-instructions/` or the SMS App rules in [`../README.md`](../README.md).
4. Add a row to the table above.
