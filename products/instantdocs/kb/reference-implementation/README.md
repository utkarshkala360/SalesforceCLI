# Reference implementations

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Working code from the two projects, as deployed in the client sandboxes. Copy patterns from here; don't deploy
these files to another org as they are (names, objects, reports and template names are client-specific).

## goaupair/ — complete, standalone build (recommended starting point)

A new client with no InstantDocs code yet: one Apex service, a report runner, a photo job, one launcher page for
every document, and URL buttons/links next to the old Conga ones.

| Path | What |
|---|---|
| `README.md` | The project README as handed over: what users click, how it works, folders, rebuild after a sandbox refresh, engine rules, open items. Use it as the template for every client README. |
| `sfdx/…/classes/GAP_InstantDocsService.cls` | Entry points for the launcher: CCSA multi-step flow `prepareCcsa` → `startThumbnails`/`thumbnailStatus`/`saveThumbnails` → `startCcsa` → `finishCcsa`; one-step documents `startDoc`; `status` (poll); `removeParts` (clean-up). Pre-check with Conga's message; wrappers per document; one `dispatch` per step; `Config` inner class without sharing (templates by name, cover file via ContentDocumentLink, engine housekeeping). |
| `sfdx/…/classes/GAP_CongaReportRows.cls` | Runs the client's own Salesforce reports (Reports API) with the first filter = `fv0`, rows keyed by sanitised column label. Tabular and summary reports; `<br>` → newline. |
| `sfdx/…/classes/GAP_ThumbJob.cls` | Queueable with callouts: 720×480 photo previews in chunks of 10 (magic-byte check, fallback to originals ≤ 2.5 MB). |
| `sfdx/…/lwc/gapIdocsLauncher` | The page every button opens (`/lightning/cmp/c__gapIdocsLauncher?c__recordId=…&c__doc=…`): progress steps, polling, Open PDF, Back to record, clean-up on failure. |
| `sfdx/…/objects/*/webLinks` | 6 WebLinks labelled "360 … (InstantDocs)": button on HF App, custom links on Opportunity, buttons on Success Workshop. |
| `templates_live/` | The 8 active template files + the cover sheet PDF + `templates.json` (names, objects, ids in the QA org). |
| `build-scripts/` | Client copies of the tools: `gapdocs.py` (= `../scripts/idocs.py`), `conga2idocs.py`, `hfp_slots.py` (photo galleries → fixed slots), `polish.py`, `make_package.py`, `make_scratch.py` (scratch-test templates T1–T5), `flow_ccsa.py` / `flow_doc.py` (generate through the button's Apex from the CLI and download), `cmp_pdf.py`, `analyze_conga.py`, `count_tags.py`. |
| `layout-changes.diff` | The only layout changes: one added line per layout (the layouts themselves are not copied; they hold the client's whole configuration). |
| `git-log.txt` | The project's commit history (5 commits, each a milestone). |

**Known issue (found after hand-over, not fixed):** `removeParts` deletes the part files `as user`. A staff user
isn't allowed to delete files created by the InstantDocs-authorised user, so the call fails, the part manager rows
stay, and the page swallows the error. Fix: do the part clean-up in system mode inside `Config`, limited to the
run's own documents (see `../case-studies/goaupair.md` §8). Don't copy the bug.

**Missing before production:** Apex test classes (≥75%), a permission set.

## hero/ — extending a client's existing InstantDocs controller

The client already had `InstantDocsCustomDocController` (written by 360). It routes by template name to wrapper
builders and dispatches `listOfWrapper`. The work extended it in its own style.

| Path | What |
|---|---|
| `apex/InstantDocsCustomDocController.cls` | The controller as left in the sandbox (routing by template name, `generateDocument`, `getWrapperJsonForTemplate`, `queryRows` helper, field maps). |
| `apex/InstantDocsCustomDocController_loanKit_patch.cls` | The Loan Agreement patch as deployed: signatories (active, primary applicant, SNo), co-applicants with NA rules, co-borrower slots 0–4, borrower address by preferred type, bank names. |
| `apex/LoanKitWrapper_v12.cls` | The earlier standalone proposal for the same data (kept for comparison). |
| `apex/LAPAppFormEntityDataSet.cls` + `Test` | The LAP App Form data set (applicant/co-applicant/guarantor rows, addresses, photos in fixed slots, unmasked mobiles) and its test class. |
| `apex/LAP_App_Form.webLink-meta.xml` | The "Generate LAP Application" button. |
| `build-scripts/build_la_v14…v16.py`, `build_ent_v6.py`, `build_ind_v6.py`, `build_pad_dates.py`, `build_keep_headings.py`, `build_keep_vernacular.py` | Template edits as labelled, asserting steps (K1, K2, … each checks its anchor count; final global checks). This is the pattern for safe XML edits. |
| `tools/` | `check_matrix.py` (automated checker over a multi-loan test matrix), `check_headings.py`, `gen.sh` / `publish.sh` (generate/publish via the CLI), `make_query.py`, `validate_tags.py`, `fields.py`, `caps_map.py`, `pdfdiff.py`, `static_diff.py`, `render.py`, `sheet.py`, `photo_lib.py`, `topdf.ps1`. Generic versions are in `../scripts`. |
| `git-log.txt` | Commit history of the Hero work (template versions and Apex changes). |

## Redaction notes

- Customer names, phone numbers, e-mails and personal paths were replaced with placeholders (`[borrower co. A]`,
  `[nodal officer]`, `<phone>`, `%USERPROFILE%`…) in these files too.
- Some **search strings** in Hero build scripts (`build_la_v15.py`, `build_la_v16.py`) were changed by that
  redaction. They show the method; they won't run against the real templates as they are. The originals stay with
  the author (`Downloads\Hero Loan Agreement Review`).
- Salesforce record Ids (templates, versions, records) are kept. They only mean something in those sandboxes.
- `goaupair/templates_live` holds the client's real templates as published (static text unchanged, including the
  staff names that sign the support letters and office phone numbers). Only the Word/PDF **metadata** (author, last
  modified by, company, reviewer names) was cleared in these copies. Internal use only.
