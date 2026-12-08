# Go Au Pair – 360 InstantDocs (parallel to Conga)

Built 2 December 2026 in the QA sandbox (`goaupair--qa`, CLI alias `GoAuPairQA`). Conga, its buttons, templates,
reports and queries are untouched; the 360 versions sit next to them. Adobe Sign send and the Account
"Dt_Time_CCSA_EchoSign_Lst_Generated__c" stamp are **not** part of this phase.

## What users click

| Label | Object / where | Document | Template(s) |
|---|---|---|---|
| 360 CCSA (InstantDocs) | HF App, actions menu (layout "HFApp Layout Rel 3.1") | Cover sheet + CCSA + Host Family Profile, one PDF | GAP 360 - CCSA, GAP 360 - Host Family Profile, GAP 360 - CCSA Package |
| 360 Transition Cover Sheet (InstantDocs) | Opportunity, Custom Links ("HF All Opp Types Rel 3", "… Tessa as PC") | Transition Cover Sheet | GAP 360 - Transition Cover Sheet |
| 360 Support Letter (InstantDocs) | Opportunity, Custom Links ("HF All Opp Types Rel 3") | Support Letter | GAP 360 - Support Letter |
| 360 Labels / Name Tags / Support Letters (InstantDocs) | Success Workshop, actions menu | Labels, Name Tags, Support Letters | GAP 360 - Workshop Labels / Name Tags / Support Letters |

The PDF is saved as a File on the record; every run is listed in the "InstantDocs Manager" tab (one entry per click).

## How it works

* `lwc/gapIdocsLauncher` – the page every button opens (`/lightning/cmp/c__gapIdocsLauncher?c__recordId=…&c__doc=CCSA|TRANSITION|SUPPORT|WS_LABELS|WS_NAMETAGS|WS_LETTERS`).
* `GAP_InstantDocsService` – pre-check (CCSA: `Conga_CCSA_Button_Val__c = 4`, same message as Conga), Apex wrapper data,
  `x360dc.DocumentGeneration.dispatch`, status, clean-up.
* `GAP_CongaReportRows` – runs the customer's **own Conga reports** through the Reports API with the Conga `fv0` value,
  so filters, sorting and formatting stay as they maintain them.
* `GAP_ThumbJob` – background job that saves Salesforce's 720×480 preview of each family photo (as Conga used).
* CCSA: CCSA part + Profile part are generated in one dispatch, then the package template puts the cover sheet
  (a picture of the Conga cover PDF) in front and appends both with `{:appendPdf}`. Part files, part manager entries and
  photo previews are deleted afterwards.

## Folder

| Path | What |
|---|---|
| `sfdx/` | Salesforce project: Apex, LWC, 6 WebLinks, 4 layouts (deploy with `sf project deploy start -o <alias> -d sfdx/force-app`) |
| `templates_live/` | Active Word file of each of the 8 InstantDocs templates + the cover sheet PDF, `templates.json` = template settings |
| `conga2idocs.py` | Conga → InstantDocs tag converter (fields, report loops, TableHide, CHECKBOX, Adobe tags, Word DATE/FILENAME/MERGEFIELD fields, hidden anchor) |
| `hfp_slots.py` | Host Family Profile photo slots (60 family + 40 other) |
| `polish.py` | Curly quotes → Word symbols; hide-section paragraphs 1 pt |
| `make_package.py` | Builds the "CCSA Package" template |
| `gapdocs.py` | CLI helper: create template, upload, publish (verified), dispatch + download |
| `flow_ccsa.py`, `flow_doc.py` | Run a document end-to-end from the command line (same Apex as the buttons) |
| `cmp_pdf.py`, `analyze_conga.py` | Compare with Conga output; list Conga tags in a template |
| `log/actions.log` | Every change made in the org; `log/layout_backup/` = layouts before our one-line additions |

Rebuild pipeline for a template: `merge_runs.py` (docx skill) → [`hfp_slots.py`] → `conga2idocs.py` → `polish.py` → `gapdocs.py publish`.

## Rebuild after a sandbox refresh

1. Authorise InstantDocs (InstantDocs Setup tab) – without it activation fails with "Missing Salesforce refresh token".
2. `sf project deploy start -o <alias> -d sfdx/force-app` (WebLinks before layouts if deploying separately).
3. For each file in `templates_live/templates.json`: `py gapdocs.py create-template "<Name>" <SObject> PDF "<Document name>"`
   then `py gapdocs.py publish <newId> templates_live/<file>.docx`.
4. Upload `templates_live/CCSA_Cover_Sheet_360.pdf` to the "GAP 360 - CCSA Package" template with title
   `CCSA Cover Sheet (360 InstantDocs)`: `py gapdocs.py upload templates_live/CCSA_Cover_Sheet_360.pdf "CCSA Cover Sheet (360 InstantDocs)" <packageTemplateId>`.

## Engine rules learned (x360dc 1.28.3)

* Wrapper data is ignored unless the template also has one record field **outside any loop** (hidden `{Name}` where needed).
* Raw Adobe Sign `{{…_es_…}}` tags fail template inspection → supplied as text from the wrapper.
* `{#Pages(X360ID.key, 200)}{%page}{/}` shows an image/PDF page at 150 pt, aspect kept; not inside a loop row; not inside
  a nested table (crash "Maximum call stack size exceeded"); originals of several MB crash too → use previews.
* `{:appendPdf}` always appends at the end. Several documents must go in **one** dispatch call.
* Template activation via REST PATCH silently does nothing; `sf data update record` works.
* Workshop Opportunity field stores 15-char Ids (Conga passed 15) – pass `id15`.

## Open items

* Apex test classes (needed before production).
* CCSA on more families; Files related list on HF App / Workshop layouts (offered).
* Adobe Sign phase; optional: automate the Vacation/Education pro-rata table (today staff attach it manually).
