# 03 · 360 InstantDocs engine rules (x360dc 1.28.3)

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Everything here was proven by generating documents in client sandboxes (Nov-Dec 2026). Source in brackets:
**[GAP]** Go Au Pair QA, **[Hero]** Hero FinCorp UAT, **[Spec]** the x360dc dev spec (`source-docs/`).
Re-verify in each new org with a scratch template before relying on a rule for a big design decision.

## 1. Objects you work with

| Object / API | Role |
|---|---|
| `x360dc__Template__c` | One template = one Word file + one base object. Fields: `Name`, `x360dc__SObject_Name__c`, `x360dc__Document_Type__c` (PDF/Word), `x360dc__Document_Name__c` (output file name, can contain merge tags), `x360dc__Object_Query__c` (SOQL the engine runs), `x360dc__Active_Version_Id__c` (**ContentVersion** Id `068…` of the Word file), `x360dc__IsActive__c`. Official docs also list a template Record Type **Main Template / Sub Template** (purpose not verified) and Document Type options DOC / DOCX / PDF / Any (Any = user picks at generation) [Official docs] |
| ContentVersion on the template (`Title = UploadedFromWord`, `PathOnClient = WordDoc.docx`) | The template file versions (old versions pile up on every publish) |
| `x360dc.DocumentGeneration.dispatch(List<Map<String,Object>>)` | Global Apex entry point; async; returns a job id (15 chars) |
| `x360dc__X360_Document_Manager__c` | One row per generated document ("InstantDocs Manager" tab): `x360dc__Batch_Job_Id__c` (18 chars), `x360dc__Status__c` (Draft/Completed/Failed; official docs also list In Progress, Merging, Finalizing), `x360dc__Created_From__c` (Detail Page Button / List View / Report / Flow/Apex), template version id, transaction id, `x360dc__Document_Version_Id__c`, `x360dc__Fail_Reason__c`, `x360dc__Template__c`, `x360dc__Parent_Record_Id__c` |
| `x360dc__Error_Log__c` | Engine errors (e.g. "Missing Salesforce refresh token", "Template rendering failed: Maximum call stack size exceeded", type "Composite Graph Failure", endpoint `composite/graph - generateDocumentsBulk`) |
| InstantDocs Setup tab (`/lightning/n/x360dc__Smart_Docs_Setup`) | Authorisation of the engine's Salesforce user — required once per org, and again after a sandbox refresh. The official docs call it App Config → **License Manager → "Authorize & Sync with Server"** ("Re-Authorize" when already active) [Official docs] |
| Invocable action "Create X360 Document Manager" (Flow / Apex) | No-code generation: `templateId`, `parentRecordId`, `parentObjectName`, `documentType` (Doc/Pdf) → `documentManagerId`, `isSuccess`, `errorMessage`. Bulk-safe; sets Created_From = Flow/Apex. **No wrapper data**: use `dispatch` when X360ID values are needed [Official docs] |
| Package permission sets `X360_InstantDocs_Admin` / `X360_InstantDocs_User` | User has Read on `x360dc__Template__c` but **no View All** → end users need Sharing Rules to see templates; see `07` §4 [Official docs] |
| Word add-in "360 InstantDocs" | Template authoring, Preview, Publish (see §9 cautions) |

## 2. Tag syntax

| Need | Syntax | Notes |
|---|---|---|
| Base-record field | `{Field__c}` | **Case must equal the API name**; wrong case prints blank silently [Hero] |
| Parent field | `{Lookup__r.Field__c}`, `{Account.PAN__c}` | Lookup *field* prints the Id → use `__r.Name` [Hero] |
| Child list (one level) | `{#Children__r}…{/Children__r}` | Add the sub-query to the Object Query. No grandchildren [Hero] |
| If / if-not | `{#Field__c}…{/Field__c}` / `{^Field__c}…{/Field__c}` | Works for booleans, blanks, lists |
| Compare | `{#StageName == "Sanctioned"}…{/}` | [Hero playbook] |
| Date format | `{Date__c | formatDate:'DD-MM-YYYY'}` | Official formats: MM/DD/YYYY, DD/MM/YYYY, YYYY/MM/DD, MMMM DD, YYYY, MMM DD, YYYY, DD MMMM YYYY; time hh:mm A, HH:mm, hh:mm:ss A, HH:mm:ss [Official docs] |
| Date offset | `{Date__c | addDays:30}`, `{Date__c | subtractDays:14}` | Chain before `formatDate` [Official docs, verify] |
| Number format | `{Amount | toFixed:2}`, `{Amount | format:2:'1,00,000':'₹'}` | Patterns `'10,000.5'` US, `'10.000,5'` EU, `'10 000,5'` Intl, `'1,00,000'` Indian. Could replace Apex formatting for record fields; wrapper values are already strings [Official docs, verify] |
| Inline if/else | `{Amount > 10000 ? "High" : "Standard"}` | Values may be quoted text or field names. Operators `== != > < >= <=`, `contains`, `startsWith`, `endsWith`, `&&`, `||` [Official docs] |
| Child totals / maths | `{Rel__r | sumBy:'Field__c'}`, `{Rel__r | calc:'length'}`, `{Rel__r | calc:'Price - $1':Discount__c}` | `calc` reaches parent values only as `$1`, `$2` arguments [Official docs, verify]. Division of two fields of a one-row child list works: `{Financial_Info_s__r | calc:'A__c / B__c' | toFixed:2}` (field names are summed over all child rows first, so only safe with one row) [Century, Dec 2026] |
| Global values | `{TODAY}`, `{YESTERDAY}`, `{THIS_MONTH}`, `{CURRENT_YEAR}`, `{User.FirstName}`, `{Organization.Name}` | Running user / org. Check `formatDate` can produce the old tool's format before replacing wrapper dates (`04` §2) [Official docs, verify] |
| Sort / first N | `{#Rel__r | orderBy:'CreatedDate':'desc' | limit:1}` | Worked on standard children; failed ("Multi error") on a managed-package files relationship [Hero] |
| Filter in loop | `| filter:"…"` **fails** ("scope parser failed to compile") | Use `{#cond}…{/}` inside the loop, or Apex [Hero] |
| Tick boxes | `{Radio(field,'value','box')}`, `{Checkbox(field,'yesno')}` | Or compute ☒/☐ in Apex [GAP] |
| Apex scalar | `{X360ID.key}` | From `listOfWrapper` or `listOfObjectFields` |
| Apex list | `{#X360ID.list}{col}{/X360ID.list}` | Loop around the **whole table row**; keys case-sensitive [Spec] |
| Image (file) | `{#Pages(X360ID.key, 200)}{%page}{/}` | ContentDocument Id; see §5 |
| Image (URL/field) | `{%Img(source, w, h)}` | Source = URL, ContentDocumentId or ContentVersionId (quoted literal or bare field name); PNG/JPEG/SVG. See §5 |
| Append a PDF | `{:appendPdf X360ID.key}` | ContentDocument Id of a PDF; see §6 |

## 3. What the template can reach

- Base object fields, parent lookups (several levels up; the Word add-in's field dropdown drills lookups up to **5
  levels** [Official docs]), **one** child level from the base object [Hero].
- Grandchildren, children of another record, filtered/ranked/numbered lists, fixed slots ("co-borrower 1-5"),
  "the address of type X", NA substitution, report data → **Apex data set (X360ID)**.
- **Never nest an `{#X360ID.*}` loop inside an `{#…__r}` loop** → "general exception" on generate [Hero].
- Inside a child loop, a base-object field resolves against the child and prints blank → use a back-reference
  (`{Credit_Application__r.Requested_Loan_Amount__c}`) [Hero].
- `Account.Name`, `FirstName`, `LastName` printed blank on Hero (Person Accounts); `Account__r.Name` merged fine on
  Go Au Pair (business accounts). Check per org.
- The template's **Object Query decides which fields are fetched**. A field missing there prints blank. The add-in
  sometimes leaves out fields used only in conditions → rebuild it with `scripts/make_query.py` [Hero].

## 4. Apex data sets (wrappers)

Also called **wrappers** or **custom variables**: every `X360ID.*` value Apex passes in. Two carriers, both JSON strings
in the dispatch map: `listOfObjectFields` (`Map<String,String>`, scalars: text or a ContentDocument Id for
`{#Pages}` / `{:appendPdf}`) and `listOfWrapper` (`Map<String,Object>`, a scalar or a `List<Map<String,String>>` table
whose row keys are the column tags). Live example: Century `InstantDocsBulkGenerationController.generateDocuments`
(`X360ID.annexureDoc`, `X360ID.bookingImage`, `X360ID.paymentSchedule`) ⇄ template "AFS- Sereya Phase 2".

- Call shape (one map per document):
  ```apex
  Map<String,Object> fm = new Map<String,Object>{
      'x360dc__Template__c' => templateId, 'x360dc__Parent_Record_Id__c' => recordId,
      'x360dc__Parent_Object_Name__c' => 'HFApp__c',          // must equal the template's base object
      'x360dc__Created_From__c' => 'Detail Page Button',      // 'Flow/Apex' also fine
      'x360dc__Status__c' => 'Draft', 'x360dc__Document_Type__c' => 'PDF',
      'listOfWrapper' => JSON.serialize(wrapper)               // Map<String,Object>: 'X360ID.key' -> value or List<Map<String,String>>
  };
  String jobId = x360dc.DocumentGeneration.dispatch(new List<Map<String,Object>>{ fm /*, more docs */ });
  ```
- **Wrapper data is ignored unless the template contains at least one base-record field outside every loop** [GAP,
  scratch tests DocGen-00001…17]. Templates built only from wrapper data need a hidden `{Name}`: 1 pt white text,
  **appended to the last top-level paragraph** (a new paragraph pushed a floating label table to page 2 and added a
  blank page) [GAP].
- `listOfWrapper` and `listOfObjectFields` both work for scalars; for the same key **`listOfWrapper` wins** [GAP].
- Values are strings (booleans work for `{#flag}` sections). Blank must be `''`, never `null` [Hero]. Format numbers
  and dates in Apex (Indian grouping 3,00,00,000; Conga date formats) [Hero, GAP].
- **Several documents must go in ONE dispatch call.** A second `dispatch` in the same transaction is silently
  dropped [GAP]. All documents of one call share the job id.
- The job id returned is 15 chars; the manager stores 18 → `WHERE x360dc__Batch_Job_Id__c LIKE '<15>%'` [GAP].
- Generation is async: poll the manager row until `Completed`/`Failed` (4-5 s interval; CCSA package ≈45 s,
  single documents ≈25 s in QA) [GAP].
- The add-in Preview never calls your Apex: X360ID blocks look empty there [Hero].

## 5. Images

| Method | Works | Does not work |
|---|---|---|
| `{#Pages(X360ID.key, W)}{%page}{/}` with a **ContentDocument Id** (image or PDF; each PDF page renders) [GAP] | Top-level key; `W=200` → 150 pt wide, aspect kept; `W=720` for a full-page cover; empty key prints nothing (safe) | Inside a loop row (renders nothing); inside a nested table ("Maximum call stack size exceeded"); multi-MB originals (same error; 1.7 MB worked, 9 MB broke) |
| `{%Img(source, w, h)}` with a URL [Hero], or a ContentDocument/ContentVersion Id [Official docs] | Record fields at root or in a child loop; **top-level** X360ID values; in table cells and floating tables | Inside text boxes; X360ID values inside an Apex loop; `{#X360ID.scalar}` sections around it inside an X360ID loop ("Multi error"); expired pre-signed URLs print nothing |

Photo galleries [GAP]: fixed **slots** (`af1…af60`) with flags `afNOn`, caption `afNCap`, image `afNImg`, category
`afNCat`, heading flag `afNHead` (= Conga TABLEGROUP heading). Each slot is "paragraph mode" (no nested table).
Use Salesforce's **720×480 rendition** of each photo (as Conga did): read
`/sfc/servlet.shepherd/version/renditionDownload?rendition=THUMB720BY480&versionId=<id>` with
`PageReference.getContent()` **in a Queueable** (a Lightning session gets an HTML page instead; check JPEG/PNG magic
bytes), save it as a temporary ContentVersion, pass its ContentDocument Id, delete it afterwards. `getContent()`
counts as a callout: do all reads before any DML in the transaction; ~10 photos per transaction (heap).

## 6. Merging documents into one PDF

- `{:appendPdf X360ID.key}` splices a PDF (ContentDocument Id) into the output **at the end, wherever the tag is**.
- Pattern [GAP]: generate the parts (each its own template/base object) in ONE dispatch → when all are Completed, read
  each output's ContentDocument Id → generate a small **package template** that shows the cover as an image
  (`{#Pages(X360ID.coverSheet, 720)}{%page}{/}`) and appends the parts in order → delete the part files and the part
  manager rows so the user sees one file and one manager entry per click.
- Every document in a merge chain must be `Document_Type = PDF` [Spec].

## 7. Template files (Word)

- Hand-built .docx files need `word/_rels/document.xml.rels` and a `sectPr` with `pgSz`; without them template
  inspection fails with "Could not copy from empty relsdoc" / "No section found" [GAP].
- Each tag must sit inside one `w:t` run (merge runs first) [Hero, GAP].
- Curly quotes in text are turned straight by the engine → store each as `<w:sym w:font="…" w:char="201C"/>` [Hero].
- No uppercase filter → `<w:caps/>` in the tag run's `rPr` [Hero].
- Raw e-sign tags (`{{AP1SigA_es_:signer1:signature}}`) fail template inspection → print them from wrapper text
  values (`{X360ID.es_…}`), same font/size as the original so the e-sign field size is unchanged [GAP].
- Word fields: replace `DATE` with wrapper values in the original format; `FILENAME` with fixed text; keep
  `PAGE`/`NUMPAGES` [GAP].
- Paragraphs that only hold a show/hide tag take a line → make them 1 pt (`scripts/polish.py`) [GAP].

## 8. Publishing and activation

1. Create the template **inactive** (activating without an active version is rejected:
   "cannot be activated without Active Version") [GAP].
2. Upload the .docx as ContentVersion (`Title=UploadedFromWord`, `PathOnClient=WordDoc.docx`,
   `FirstPublishLocationId=<template>`).
3. Set `x360dc__Active_Version_Id__c` (+ `x360dc__Object_Query__c` if needed), then `x360dc__IsActive__c = true`.
4. Re-query to prove it; download the version and compare bytes. `scripts/idocs.py publish` does all of this.
- `sf api request rest --method PATCH` on `x360dc__Template__c` silently changed nothing in one org [GAP] (it
  worked in another [Hero]) → use `sf data update record -s x360dc__Template__c -i <id> -v "Field='value'"` (ids
  unquoted inside the value string is fine) and always verify.
- If InstantDocs is not authorised, activation resets itself and dispatch stays in Draft; Error_Log:
  "Missing Salesforce refresh token" → InstantDocs Setup tab → authorise [GAP].
- Back up the template record (active version id + query) before every publish → one-step rollback [Hero].
- Keep a scratch template for risky tests: a broken tag can leave generations stuck for everyone using a live one.

## 9. Output, files and users

- The output is a File linked to the parent record (Files / Notes & Attachments related list) plus a manager row.
- Files are **created by the InstantDocs-authorised user**, not by the user who clicked [GAP, staff test 2 Dec 2026].
  A normal user's `delete as user` / `WITH USER_MODE` query of those files fails or returns nothing → do engine-file
  housekeeping (part files, manager rows, template assets such as a cover sheet) in a `without sharing` class.
- A user's file queries only return files they own or that are shared with them; template assets (cover sheet) must
  be looked up in system mode via `ContentDocumentLink` on the template [GAP: "Cover sheet file not found"].
- Output file name = `x360dc__Document_Name__c` (merge tags allowed); use plain-text fields — a hyperlink formula
  puts HTML into the file name [Hero].

## 10. Word add-in and Word for the web [Hero]

- Preview renders **into the open document**, uses the **active Salesforce version** (not the open file) and never
  calls Apex. "Continue to Preview" caches a snapshot; a later Publish can upload that stale snapshot. Judge only
  documents generated by the real button.
- The record picker searches by Name only and shows 5 results.
- Word for the web paginates differently: huge font size on an empty run (a 1638 pt space stretched a row over
  2.5 pages), long runs of spacer paragraphs, section breaks on their own empty paragraph, rotated text boxes (not
  drawn), header text boxes (can't be moved). Fix them in the file.
- Replace with Match case off upper-cases the replacement when the found text is all caps.

## 11. Official docs vs. what we proved (decided 2026-12-04)

The official 360 InstantDocs knowledge base (360instantdocs.com, Word Add-In / Feature / Installation guides) disagrees
with this file in a few places. **General rule: our KB wins over the official docs.** Use the official guides
(`official-docs/`) for standard no-code features and client-facing wording, and mark facts taken only from them
[Official docs] ("verify" = not yet proven on a scratch template). Decisions:

| # | Official docs say | Decision |
|---|---|---|
| 1 | `{FieldName}` is case-insensitive | **Treat tags as case-sensitive.** Write every tag in the exact API-name case and check with `scripts/validate_tags.py`. Wrong case printed blank on Hero (x360dc 1.28.3). |
| 2 | Templates must be built with the Word add-in | **The Word add-in is the preferred mode**: use it by default and recommend it to clients. Building or editing the .docx by script and publishing from the CLI (§7, §8, `scripts/idocs.py publish`) is allowed when the add-in can't do the job: Conga conversions, scripted bulk edits, a machine where the add-in doesn't work. It needs explicit approval and a backup, as for any publish. |
| 3 | `x360dc__Active_Version_Id__c` holds the ContentDocument ID | **Use the KB: ContentVersion Id (`068…`).** That is what `scripts/idocs.py publish` and Hero's `publish.sh` set and verify, and what the Go Au Pair org returned (`templates_live/templates.json`). |
| 4 | Object names such as `x360dc_x360_Document_Manager__c`, `x360dc_Template__c`, namespace `x360InstantDocs__` | **Use the KB names:** `x360dc__X360_Document_Manager__c`, `x360dc__Template__c`, namespace `x360dc`. Don't copy API names from the official guides. |
| 5 | Lookups "up to 5 levels" | The add-in dropdown drills **parent lookups** up to 5 levels (§3). It does not mean grandchild loops; those still need Apex. |
