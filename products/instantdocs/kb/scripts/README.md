# Scripts

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Python 3.12+ on Windows (`py`). Most need `lxml` and/or `pymupdf`; `pdfdiff.py` needs Poppler's `pdftotext`.
Scripts that talk to the org use the Salesforce CLI at `%APPDATA%\npm\sf.cmd` and the alias in **`IDOCS_ORG`**
(`set IDOCS_ORG=ClientQA`, PowerShell `$env:IDOCS_ORG='ClientQA'`). If `lxml` is a user install, run the scripts
**without** `python -I`.

These are the generic versions. The originals as used in each project (with that client's names and Ids) are in
`../reference-implementation/goaupair/build-scripts` and `../reference-implementation/hero/tools`.

## Org helper

| Script | Usage | Notes |
|---|---|---|
| `idocs.py` | `py idocs.py check` · `templates` · `errors [n]` · `runs [n]` · `download <ContentVersionId> <out>` | Read-only. `check` = user, packages, templates, recent InstantDocs errors (shows "Missing Salesforce refresh token" when InstantDocs isn't authorised). |
| | `py idocs.py create-template <Name> <SObject> <PDF\|DOCX> <DocumentName> [query.soql]` | **Write.** Creates the template inactive. |
| | `py idocs.py upload <file> <Title> <FirstPublishLocationId>` | **Write.** Uploads a file (cover PDF, asset) linked to a record or template. |
| | `py idocs.py publish <templateId> <file.docx> [query.soql]` | **Write.** New version → set active version → activate → re-query and compare bytes. Backs up the template record first (`./log/backup_*.json`). |
| | `py idocs.py dispatch <templateId> <recordId> <SObject> <PDF\|DOCX> <fields.json\|-> <wrapper.json\|-> <out>` | **Write.** Runs `x360dc.DocumentGeneration.dispatch`, waits, downloads the output. For scratch tests. |

Every write is appended to `./log/actions.log` (in the current folder) with the Ids it created or changed. Clean-up
and rollback work from that log. Get the user's OK before each write.

## Conga template → InstantDocs template

| Script | Usage | What it does |
|---|---|---|
| `count_tags.py` | `py count_tags.py a.docx [b.docx …]` | Counts Conga text tags, MERGEFIELDs and tables per template (sizing). |
| `analyze_conga.py` | `py analyze_conga.py merged.docx` | Lists every `{{TAG}}` with its part and Conga table block, and whether TableStart/End are in one row. |
| `conga_text_fields.py` | `py conga_text_fields.py file.docx` | `{{FIELD}}` tags with their TableStart/TableEnd context. |
| `fields.py` | `py fields.py conga\|ids file.docx > out.tsv` | MERGEFIELDs (with group) or InstantDocs tags (with loop stack), in document order. Good for mapping sheets. |
| `conga2idocs.py` | `py conga2idocs.py X.merged.docx X_a.docx schema\Base.json --prefix BASE_ [--parent ACCOUNT_=Account__r:schema\Account.json] [--scalar AccountInfo] [--blank Column1] [--lookups lookups.json] [--fixed-filename "…"] [--anchor Name] [--cover] [--append KEY]` | The converter. Input must be run-merged first (`merge_runs.py` from the docx skill). Writes `X_a.docx`, `X_a.docx.map.json` (fields, loops+columns, scalars, dates, hides) and `X_a.docx.adobe.json` (e-sign tags). Check the report: **UNKNOWN** tags and "parts still containing {{" must be empty. |
| `polish.py` | `py polish.py X_a.docx X_v1.docx` | Curly quotes → `w:sym` (the engine straightens them); paragraphs holding only show/hide tags → 1 pt high. |
| `caps_map.py` | `py caps_map.py conga.docx ids.docx` | MERGEFIELD switches (`\* Upper`, `\@`, `\#`) vs the new tags: reports caps and format mismatches. |
| `photo_lib.py` | import | Replaces a floating photo text box with a floating one-cell table holding `%Img` (images don't work in text boxes). |
| `make_package.py` | `py make_package.py out.docx` | Minimal valid hand-built template: cover image + `{:appendPdf}` parts + hidden `{Name}` anchor. Copy and adapt the keys. |

## Field and query checks

| Script | Usage | What it does |
|---|---|---|
| `validate_tags.py` | `py validate_tags.py template.docx BaseObject schema_dir` | Every non-X360ID tag against the org describes with **exact case**, resolving loop context. Missing describes are fetched with the CLI (`IDOCS_ORG`). |
| `make_query.py` | `py make_query.py template.docx BaseObject schema_dir [existing.json] > query.soql` | Builds `x360dc__Object_Query__c` from all tags (child loops → sub-queries). Use it when the add-in's query misses fields. |

## Compare outputs

| Script | Usage | What it does |
|---|---|---|
| `pdfdiff.py` | `py pdfdiff.py old.pdf new.pdf [context]` | Word-level text diff of two PDFs (quotes normalised); prints page counts. |
| `cmp_pdf.py` | `py cmp_pdf.py new.pdf old.pdf [old_first_page]` | Page-by-page word diff; use the offset when the old PDF has extra leading pages. |
| `static_diff.py` | `py static_diff.py conga.docx ids.docx` | Static text of the two templates with tags removed: finds wording drift before generating. |
| `render.py` | `py render.py file.pdf outprefix [zoom] [pages]` | Pages → PNG, to look at them. |
| `sheet.py` | `py sheet.py out.png 0.3 a.pdf [b.pdf …]` | Contact sheet: all pages of each PDF in one row (spot page-count/layout drift fast). |
| `topdf.ps1` | `powershell -File topdf.ps1 a.docx b.docx` | .docx → PDF with desktop Word (for a quick look at a template). |

## Adapting to a new client

- `conga2idocs.py`: set `--prefix` to the Conga master prefix (`OPPORTUNITY_`, `HFAPP_`…), add `--parent` for parent
  objects used in tags, put tags the describe can't resolve in `--lookups` JSON, and set `--scalar` to the
  single-row aliases. Default report column naming = the sanitised column label (lower case, non-alphanumerics → `_`).
  That is how `GAP_CongaReportRows` keys rows, so the Apex and the template agree.
- `hfp_slots.py` (Go Au Pair build scripts) is the example of a client-specific pre-step (photo gallery loops →
  fixed slots). Write one per client when a template has image loops.
- Keep each client's adapted copies in that client's `build\` repo, not here.
