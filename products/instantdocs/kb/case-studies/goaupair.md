# Case study: Go Au Pair (Conga → 360 InstantDocs, in parallel)

**Client:** Go Au Pair (au pair agency, US) · **Org:** QA sandbox `goaupair--qa` (CLI alias `GoAuPairQA`) ·
**Dates:** 1–2 Dec 2026 · **Packages:** 360 InstantDocs x360dc 1.28.3, Conga Composer 8.307, Adobe Acrobat Sign 24.32 ·
**Result:** all 6 Conga documents working in InstantDocs, with "360 …" buttons next to the Conga ones, about 4 hours
after the first prompt. Then client feedback, a plan of action, and a read-only check after the client's own test.

Full log: `session-log/part4-goaupair.md`. Gap analysis: `goaupair-gap-analysis.md`. Code and templates:
`../reference-implementation/goaupair/`.

## 1. What we were given

- A deck from the client (`CongaConfig_v1.0_….pptx`): screenshots of the Conga "CCSA to EchoSign" link (full URL with
  all parameters), the 9 Conga reports and the 3 templates.
- One signed output (33-page PDF) with a real family's data, kept in `src\` only and never shared.
- Sandbox access (System Administrator).

## 2. Timeline

| Time (UTC) | Step | Result |
|---|---|---|
| 1 Dec 18:59 | Read the deck (including slide images) and the sample | What the button does, the risks, what to ask |
| 19:02–19:32 | Connect the CLI, scan the org read-only | 8 Conga buttons (deck showed 1), 6 templates in use, reports, layouts; InstantDocs installed but never used/authorised; 74,055 contacts with real e-mails |
| 19:01–19:45 | Gap analysis + questions (Claude Doc) | Parameter table, gaps, other buttons, risks, what else could break, 11–14 questions |
| 19:18–19:47 | Gate A decisions from the user | Adobe Sign stays; run in parallel; "same as Conga"; all 6 docs; leave the date stamp out of the demo; no need to run Conga |
| 19:59–20:04 | User authorised InstantDocs in the org (Setup tab) | Unblocked generation ("Missing Salesforce refresh token") |
| 20:04–20:50 | Scratch tests T1–T5 (DocGen-00001…17) | Engine rules proven (below) |
| 20:50–21:49 | Build CCSA: Apex service, report runner, photo previews, 3 templates, LWC launcher, button | 32-page package for the test family |
| 21:49–22:24 | Build the other 5 documents with the same pipeline | Transition Cover Sheet, Support Letter, Workshop Labels / Name Tags / Support Letters |
| 22:24–22:50 | Demo prep, user's first runs | Fixed: cover-sheet lookup for other users; three manager rows per click; explained the "missing" expense page; where files show |
| 22:46–23:00 | Clean-up (approved list) and "save everything" | Org left with active versions + assets + 2 demo outputs; git repo, README, templates_live |
| 2 Dec 12:34 | Client feedback → evaluation, plan, questions (no changes) | See `../references/07-feedback-adobe-production.md` §1 |
| 2 Dec (later) | Read-only check of the client's own test run | Found leftover part files for a staff user (§8) |

Git history (local repo): a309f6c CCSA package → ac30a5a other 5 documents, all labelled 360 → b48468b cover-sheet
fix + clean-up on failure → 879841c one manager entry per click → 238ff88 save state.

## 3. What the old button did (from the URL)

| Part | Detail | How we matched it |
|---|---|---|
| Pre-check | `DC`/`DCL`: blocked unless `Conga_CCSA_Button_Val__c = 4`, with a long message | Same check and same message in Apex |
| Data | 9 Conga **reports** (Parents, Children, AccountInfo, AccountFiles, Infants, EduCare, SpecialCare, AccountFiles2, Country), filtered by the Account (the HF App's grandparent) or the Opportunity | `GAP_CongaReportRows` runs the client's **own reports** through the Reports API with `fv0` |
| Templates | Cover sheet (a **PDF**) + CCSA (Word, with Adobe text tags) + Host Family Profile (Word, with photo galleries), merged into one PDF in that order | 2 InstantDocs templates + a package template (cover as an image on page 1, `{:appendPdf}` for the two parts) |
| Field update | `MFTS*`: Account `Dt_Time_CCSA_EchoSign_Lst_Generated__c = NOW()` on every click | Left out of the demo (decision); plan item after the client's answers |
| E-sign | `ESVisible=1`, recipients from contact roles, name, message, data mapping, custom field, reminders | Next phase; evidence shows Conga leaves a **draft** |

## 4. Engine rules proven by the scratch tests

1. Wrapper data is ignored unless the template has a base-record field outside loops → hidden `{Name}` anchor.
2. `listOfWrapper` wins over `listOfObjectFields` for the same key.
3. Raw Adobe `{{…_es_…}}` tags fail template inspection → send them as `{X360ID.es_…}` text values.
4. `{#Pages(X360ID.key)}{%page}{/}` renders an image or a PDF page; a PDF cover rendered as an image sits on page 1.
5. `{#Pages(rowField)}` inside a loop renders nothing → fixed photo slots (60 family + 40 other, sized from the
   largest family in the org) with show/hide flags.
6. `{:appendPdf}` always appends at the end.
7. Several documents must go in **one** dispatch; the job id is 15 characters, the manager stores 18.
8. A hand-built .docx needs `word/_rels/document.xml.rels` and a `sectPr` with `pgSz`.

## 5. What was built

- `GAP_InstantDocsService` (with sharing) + inner `Config` (without sharing: templates by name, cover file,
  engine housekeeping), `GAP_CongaReportRows`, `GAP_ThumbJob` (Queueable, 720×480 previews, chunks of 10).
- LWC `gapIdocsLauncher`: one page for all 6 documents (`c__doc`), progress steps, polling, Open PDF, clean-up on
  failure.
- 8 templates: "GAP 360 - CCSA", "- Host Family Profile", "- CCSA Package", "- Transition Cover Sheet",
  "- Support Letter", "- Workshop Labels", "- Workshop Name Tags", "- Workshop Support Letters".
- 6 WebLinks labelled "360 … (InstantDocs)": a button on the HF App layout, custom **links** next to Conga's links on
  the Opportunity layouts, buttons on the Success Workshop layout. Each layout change = one added line
  (`../reference-implementation/goaupair/layout-changes.diff`).
- Conversion: `merge_runs` → `hfp_slots.py` (photo galleries → slots) → `conga2idocs.py` → `polish.py` → publish.

## 6. Verification

- CCSA package: 32 pages for the test family (with photos, ~45 s); 37 pages for a real family after the cover fix.
- Support Letter: text identical to Conga's saved output for the same record except the date.
- Workshop: labels 4 pages, name tags 5, letters 28 for a 28-person workshop.
- Data quirks matched: 15-character Ids in text fields (`id15`), `<br>` in report text, Conga date formats.

## 7. Issues found while the user tried it

| Symptom | Cause | Fix |
|---|---|---|
| "Cover sheet file not found" (user is an admin) | Cover PDF owned by the builder's user; user-mode file query doesn't return it | Look up via the template's ContentDocumentLink in system mode; delete temp files when a run fails (24 leftovers removed) |
| "InstantDocs Manager is saving three docs per generation" | Part documents of the 2-step CCSA run | Delete part manager rows after the package completes |
| "Expense table on the last page is missing" | Not a Conga output: staff attach a pro-rata PDF (from an Excel workbook) to the Adobe agreement days later | Explained with attachment dates; question added for the client |
| "Where can they see the generated doc?" | HF App and Workshop layouts have no Files list; Conga posted outputs to Chatter | Offered to add the Files related list (one line per layout); not yet approved |
| "What is GAP?" | Prefix from the client's own naming (`GAP_HFP.docx`) | Explained; offered to rename |

## 8. After the client's test (read-only finding, 2 Dec)

The client ran the CCSA as a staff user (profile "0gapForce PC Base - EduCoord&FltCoord", HF App
`a0TTP00000ogUPz2AM`, 04:44 UTC, DocGen-00085/86/87). The package was fine, but both **part PDFs**
(ContentDocuments `069TI00000CzlfpYAB`, `069TI00000CzlfqYAB`) and their **two part manager rows** stayed.
The files were created by the InstantDocs-authorised user (System Administrator). `removeParts` deletes them
`as user`, which a staff user isn't allowed to do, so the call fails. The step that deletes the manager rows never
runs, and the page swallows the error.
**Plan item (not done; needs approval):** do the part clean-up in system mode inside `Config`, limited to the run's
own part documents, and log failures. No org changes were made.

## 9. Client feedback (2 Dec) and plan

They generated the CCSA as a staff user after granting permissions. They accepted the missing date stamp for now
(overwrite on each press is fine), asked about the validation check, Adobe Sign sending (two-step is acceptable this
week), the Word plug-in, and a field-by-field check before production. The evaluation, the 9-item plan and the 5
questions are in `../references/07-feedback-adobe-production.md` §1 and `session-log/part4-goaupair.md`
(2 Dec 12:35).

## 10. Open items at hand-over

Apex test classes (≥75%) · permission set "GAP 360 InstantDocs User" · Account date stamp (after answers) ·
"Prepare Adobe Sign agreement" (draft) · system-mode part clean-up (§8) · Files related list on layouts ·
mapping sheet for the client · production checklist.

## 11. Lessons

- The deck + one sample + the org were enough. Don't run the old buttons in a sandbox with real e-mails.
- Ask the org first. It answered the report filters, recipients, button formula and template questions.
- Check InstantDocs is authorised before building anything.
- Test as a non-owner, non-admin user before the demo. Both user-related bugs only showed up for other users.
- Know where the PDF appears on the record before the demo.
- One service, one launcher and one converter pipeline for all documents made documents 2–6 fast.
