# 06 · Verify, demo, clean up, save

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

## 1. Verify (the client rejects tiny differences)

1. **Generate through the same Apex the button uses**, from the CLI, so you can repeat it quickly:
   `reference-implementation/goaupair/build-scripts/flow_ccsa.py <recordId> out.pdf` (multi-step) and
   `flow_doc.py <recordId> <DOC> out.pdf` (one-step) call the `@AuraEnabled` methods via anonymous Apex
   (`System.debug('OUT=' + JSON.serialize(...))`, parse only `USER_DEBUG` lines), poll, download.
2. **Compare with the old tool's output for the same record**:
   - text: `scripts/pdfdiff.py old.pdf new.pdf` (word diff) or `cmp_pdf.py`; every difference is a bug, data drift
     (record changed since the sample — check `LastModifiedDate`), or an agreed change. Write down which.
   - pages: same count; render with `render.py` / `sheet.py` and look (clipped text, wrapped dates, empty pages,
     headings alone at a page end, photos present and in order).
   - images: count per page (`pymupdf`), cover on page 1, photo order = report order.
3. **Edge records**: no children, many children, no photos / most photos, long addresses, blank fields, each
   record type. On Hero a 13-record test matrix with an automated checker (`check_matrix.py`) caught what single
   samples did not.
4. **Run it as a real user profile**, not only as admin: permissions, file visibility, clean-up. (Go Au Pair: the
   cover-sheet lookup failed for a non-owner admin; the part clean-up failed for a staff profile.)
5. Results go into the doc's "Build status" with DocGen numbers and page counts.

Go Au Pair results: CCSA package 32 pages for the test family with photos (~45 s); Support Letter text identical to
Conga's saved output except the date; Workshop labels 4 pages, name tags 5, letters 28 for a 28-person workshop.
Hero LA: text identical to the Conga sample over 30 pages except the 3 changes Hero asked for.

## 2. Where users find the generated PDF (answer this before the demo)

- The launcher page's **Open PDF** button, right after generation.
- **Files** related list on the record (in Lightning, **Notes & Attachments** also lists files). Check each layout
  has one: Go Au Pair's HF App and Workshop layouts had neither — Conga outputs were visible only because Conga
  posted them to **Chatter**. Offer to add the Files related list (one line per layout, backed up).
- **360 InstantDocs Custom Related List Component** on the record page (generation history; setup in `05` §8) [Official docs].
- **InstantDocs Manager** tab: every generated document with status, template and record (one row per document —
  multi-part runs must delete their part rows to show one per click).

## 3. Demo script (pattern used for Go Au Pair)

- **Before**: log in, open the test record, hard refresh (Ctrl+Shift+R), do one practice run, open the client's
  target PDF in a second window.
- **Steps**: show the old button is still there (parallel run) → actions menu ▾ → "360 …" → narrate the progress
  steps (pre-check, photos, generating parts, joining) → Open PDF → walk through it page by page against the target
  (table: pages · what to show · same as target) → point out e-sign tags kept → back to record → Related → Files.
- **Other documents**: which record and link for each.
- **Avoid**: clicking the old tool's e-sign/e-mail buttons in a sandbox with real addresses, and the InstantDocs
  wizard's **"Send email with generated document"** toggle [Official docs].
- **Differences to explain**: today's date, cover sheet is a picture of the page (text not selectable), anything
  left out of the demo scope (field stamp, e-sign send).

## 4. Clean-up (Gate C: list first, delete after approval)

1. **Inventory** everything the build created: templates (active? version), every ContentDocument linked to each
   template (old versions = not the active one; keep assets like the cover), generated outputs and manager rows by
   creator and record, temporary files (previews, parts), scratch templates, test data.
2. Present the delete list with counts; **keep** the user's own demo outputs unless told otherwise.
3. Delete in small batches, log each id in `log/actions.log`; files go to the Recycle Bin (15 days).
4. **Verify the end state**: every template active and its active version exists; only the kept outputs remain;
   InstantDocs Manager shows only those.

Go Au Pair numbers: 74 test items, then 24 leftovers, 35 part manager rows, then 73 more (21 old template
versions, 26 test PDFs, 26 manager rows). "Remove templates that are not active" turned out to mean the old Word
**versions** (all 8 templates were active) — say so explicitly.

## 5. Save (every session end, and when asked "save everything")

- `git commit` in `build\` with a meaningful message (history: `reference-implementation/*/git-log.txt`).
- Retrieve everything you deployed back from the org into `build\sfdx` and confirm it matches the repo.
- `templates_live\` = the active file of each template + `templates.json`.
- `README.md` in `build\`: what users click (table), how it works, folders, **rebuild after a sandbox refresh**
  (authorise InstantDocs → deploy → create templates + publish → upload assets), engine rules learned, open items.
  Example: `reference-implementation/goaupair/README.md`.
- Memory note: client, org alias, decisions, template ids, test records, what's done, open items.
- Explain naming the client may ask about (e.g. "GAP" = the client's own abbreviation used as prefix).
