# Products (InstantDocs, Call Anchor, SMS App, …)

- Product knowledge lives in `products/<product>/`, not in customer folders. Index: `products/README.md`.
- Before working on a product in any customer folder, read `products/<product>/README.md`. Its "Rules in this repo" section applies on top of these global rules. Open the `kb/` files it points to when the task needs them.
- A product KB may have been written for another setup (Windows, a standalone repo, `-m` deploys). Where its text disagrees with `critical-instructions/`, these rules win. If the README doesn't settle a clash, stop and ask.
- Per-customer product notes go in `customers/<customer>/docs/<product>/`; client files and raw org pulls go in `workspace/<customer>/<product>/` (git-ignored). Customer personal data never goes in `products/`, `docs/` or `backups/`.
- When you learn something reusable about a product (engine rule, error → fix, gotcha), add it to that product's KB, not only to memory.
