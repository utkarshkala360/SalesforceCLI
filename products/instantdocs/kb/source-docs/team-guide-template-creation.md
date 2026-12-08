# Building document templates with 360 InstantDocs: team guide

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

This is how to build a Word template in **360 InstantDocs** (Salesforce managed package `x360dc`) that produces the same document the client gets today: same text, same layout, same data, same page count.

It comes from the Hero FinCorp migration (Conga → InstantDocs: Loan Agreement eSign/Manual, LAP Application Form Entity/Individual). Hero is the worked example throughout, but nothing here depends on Hero or on Conga.

> **Golden rule:** clients reject even tiny differences. Measure every template against a real output of the current system, for the same record, page by page. "Looks fine" is not a test.

---

## 1. Collect these from the client before building anything

For Hero we got the Conga templates and Conga's own output PDFs. Other clients may have no Conga, another tool, or only a paper form. Either way, ask for this list up front.

| # | Ask for | Why it matters |
|---|---|---|
| 1 | **Target document samples**: 2–3 real, final outputs (PDF) of each document, ideally for different kinds of records (company vs individual borrower, with and without co-applicants or guarantors, etc.) | This is the "truth" you diff against. Without it you can only guess layout and wording. |
| 2 | **The Salesforce record behind each sample** (record Id or a unique number like an application number) | You must generate from the *same* record to compare. |
| 3 | **The current template file**, if one exists (Conga/Drawloop/Word mail-merge .docx, or the Word original the PDF came from) | Gives exact text, fonts and box layout. Rebuilding from a PDF alone is slow and error-prone. |
| 4 | **The data rules**: queries, filters and "if blank print NA" logic. In Conga these are the Query records and the button/Apex that launches Conga. | Hidden rules (e.g. "only active signatories of the primary applicant") are where most mismatches come from. |
| 5 | **Which object the document starts from** (Opportunity? Loan Application? a custom object?) and where users click to generate it | It decides how far each field is reachable and where the button goes. |
| 6 | **Expected changes**: anything the client wants *different* from today (new address, new officer name, unmasked phone numbers…) | Keep a written list so "differences" you introduce on purpose are not reported as bugs. |
| 7 | **Sandbox access + a test user**, and who else is editing that org | Others may edit the same Apex/templates at the same time (it happened on Hero). |
| 8 | **Output format** (PDF or Word) and **file-naming convention** | Set on the template record (`Document Type`, `Document Name`). |

**If the client has no current system** (only a paper form or a Word draft), ask for one fully filled sample and the field-to-data mapping in a sheet: *label on the form → Salesforce object.field*. Agree on that sheet before building.

**Check samples are current.** Data changes after a sample is generated. On Hero a loan's constitution and co-applicants were edited after the Conga run, so some differences were the data, not the template. Note each sample's date and check the record's `LastModifiedDate`.

---

## 2. Understand the engine before you start

### 2.1 Tag syntax (docxtemplater-style)
| Need | Syntax |
|---|---|
| Field on the base record | `{Field__c}` |
| Parent lookup | `{Account.PAN__c}`, `{Credit_Application__r.Name}` |
| Child list (one level only) | `{#Credit_Facilities__r}…{/Credit_Facilities__r}` |
| If not blank / if blank | `{#Field__c}…{/Field__c}` / `{^Field__c}NA{/Field__c}` |
| Compare | `{#StageName == "Sanctioned"}…{/}` |
| Format a date | `{Date__c | formatDate:'DD-MM-YYYY'}` |
| Sort / take first N | `{#Repayment__r | orderBy:'CreatedDate':'desc' | limit:1}` |
| Image | `{%Img(source, widthPx, heightPx)}`: source = URL or Salesforce File Id |
| Apex-supplied data | `{#X360ID.someList}…{/X360ID.someList}`, `{X360ID.someValue}` |

### 2.2 Rules learned the hard way
1. **Tag case must match the API name exactly.** `{DSA_NAME__c}` prints blank when the field is `DSA_Name__c`. No error, just blank. Validate every tag against the org's field list (see §6).
2. **Only one child level** from the base object. Grandchildren, children of another record, filtered/ranked lists, fixed slots ("co-borrower 1–5") need Apex (§4).
3. **The template's stored query (`x360dc__Object_Query__c`) decides which fields are fetched.** If a field is missing there it renders blank. The Word add-in sometimes leaves fields out (e.g. fields only used inside conditions). Regenerate and test the query yourself.
4. **Lookups print the Id.** Use `Lookup__r.Name`.
5. **`Account.Name` may not be what you want.** On Hero, `Name_for_sanction_letter__c` held the *contact person* on company loans. Check what each field actually holds on 3–4 real records.
6. **Curly quotes become straight quotes.** To keep ‘ ’ “ ”, store each as a Word symbol (`<w:sym w:char="2018"/>`) in its own run.
7. **No uppercase filter.** Use Word's *All Caps* font setting on the tag's run.
8. **Number formats**: format in Apex (e.g. Indian grouping 3,00,00,000) if the template can't.
9. **`filter:` with a condition failed** in our tests ("scope parser failed" / "Multi error"). Use `{#Field}` sections inside the loop, or Apex.
10. **Images (`%Img`):**
    - work with a direct record field, a field reached through a child-record loop, or a **top-level** Apex value (`X360ID.photoUrl`)
    - are **ignored** for values inside an Apex-data loop
    - **fail inside floating text boxes**: put the image in a table cell or a positioned (floating) table
    - **never** wrap `%Img` in `{#X360ID.value}` sections inside an Apex loop; generation fails with "Multi error"
    - an empty or expired URL prints nothing, which is safe
11. **The add-in "Preview" is not the real output.** It never calls your Apex data, it renders into the open document (it can overwrite your file), and it uses the *active Salesforce version*, not the open file. Always judge from documents generated through the real button/Apex.

---

## 3. Process: build, diff, fix, repeat

1. **Inventory** each document: base object, sample PDFs, source template, data rules.
2. **List every field** in the source template with its formatting (caps, date format, "NA if blank") and what the sample shows for it.
3. **Decide where each field comes from**: direct, one child loop, or Apex (§4).
4. **Build the template** in Word.
   - **Script edits for anything repetitive:** caps, tag renames, quote fixes. A small Python script per version that asserts every change makes rework safe and reviewable.
   - **Keep the original layout objects:** text boxes, tables, borders. Don't redraw.
5. **Publish** to a *scratch* template first (§7), then generate the client's sample records.
6. **Diff against the target PDF:**
   - **Text:** extract text from both PDFs (`pdftotext`), normalise spaces, word-diff. Every difference is a template bug, data drift (record changed after the sample), or an agreed change. Write down which.
   - **Pages:** same page count, and render pages side by side and look. Watch for clipped text, wrapped dates, boxes pushed down and empty pages.
7. **Test edge-case records**:
   - zero, one and many co-applicants/guarantors, both company and individual
   - blank fields
   - sanctioned vs not
   - long addresses
   - expired photo links

   Build a small automated checker:
   - no leftover `{tags}`, "null" or "undefined"
   - key values present
   - row numbering right
   - blank forms printed when lists are empty
8. **Only then publish to the live template**, and regenerate once from the live template to confirm.

---

## 4. Apex data sets (X360ID)

When the template can't reach the data, an Apex class builds it and passes JSON to generation as `listOfWrapper`. Keys look like `"X360ID.coApplicants": [ {row}, {row} ]`.

- **Routing:** one controller picks the builder by **template name** (e.g. names containing "app form" and "lap" → the LAP App Form builder). Name new templates so they route correctly, and keep the routing list documented.
- **Copy the old system's rules exactly:** filters, numbering (`SNo`), "NA" substitutions, fixed slots.
- **Values are strings;** blank must be `''`, never `null`.
- **Pre-generation side effects:** Conga's launch button on Hero *wrote data before generating*: it copied the latest photo URL, pin codes and addresses onto the Account and linked address records to co-applicants. InstantDocs doesn't run that step, so the same fields were stale or empty. Read the old launcher code and compute those values in your Apex instead (from the source records).
- **Test read-only** first: call the method that returns the wrapper JSON (e.g. `getWrapperJsonForTemplate(recordId, templateId)`) in anonymous Apex and inspect it before generating anything.
- **Images from Apex:** expose them as **top-level** values (e.g. `X360ID.applicantPhotoUrl`, `X360ID.coAppIndPhoto1..5`) and bind fixed template slots to them. Check the link hasn't expired (S3 pre-signed links carry `X-Amz-Date` + `X-Amz-Expires`).
- **Deploying:**
  - retrieve the class first and commit the original to git
  - diff against the org **right before every deploy**, because someone else may have edited it
  - deploy with `--test-level NoTestRun` in sandboxes (dry-run first)
  - commit the change

---

## 5. Layout pitfalls (Word for the web and PDF rendering)

| Symptom | Cause | Fix |
|---|---|---|
| Extra pages / tall table rows in Word for the web | Absurd font size on an empty run (e.g. a 1638 pt space) | Find runs with huge `w:sz`, set to normal |
| Empty page | Two page breaks with only empty lines or an empty table between them; long runs of empty "spacer" paragraphs; trailing empty paragraphs at document end | Remove the extra breaks/spacers; use "page break before" on the heading instead of manual breaks |
| Heading alone at the bottom of a page | No "keep with next" | Set *keep with next* on the heading and spacers; for sections that should start a page use *page break before* |
| A box (e.g. a declaration) split across pages | Bordered paragraphs can split | *Keep with next* + *keep lines together* on its paragraphs |
| Text clipped at the bottom of small boxes | Tight text-box height + inner padding | Remove top/bottom inner padding on those boxes only |
| Date wraps at the hyphen ("10-12-" / "2026") | Box too narrow for the padding | Reduce side padding a little (not to zero, or it touches the border) |
| Rotated watermark missing in the web | Word for the web doesn't draw rotated text boxes | Un-rotate or replace |
| Blank-form sections missing | Old tool printed an empty form when a list had no rows | Add an inverted `{^X360ID.list}` copy of the block (values emptied, row number "1") |
| Changing padding on "all boxes" breaks labels | Many template boxes have zero padding by design | Change only the boxes you mean to (filter by the tag inside) |

Always compare the **InstantDocs PDF**, not your own Word-to-PDF conversion. They render alike, but the client sees the InstantDocs output.

---

## 6. Tools worth reusing

All of these are small Python/shell scripts from the Hero work (folder `Downloads\Hero App Form LAP Review\tools`); ask Dhruv for them.

- **`validate_tags.py`:** checks every tag against the org's field describes, *with exact case*, including loop context.
- **`make_query.py`:** rebuilds the template's Object Query from all tags (fields, conditions, child sub-queries).
- **`pdfdiff.py`:** word-level diff of target PDF vs generated PDF.
- **`caps_map.py`:** maps old-template fields with `\* Upper` / date switches to template tags and lists missing caps/formats.
- **`render.py` / `sheet.py`:** render pages / contact sheets to look at layouts.
- **`gen.sh`:** generate through the real controller, poll the Document Manager record, download.
- **`publish.sh`:** back up the template record, upload a new version, set it active (plus query), and verify the bytes.
- **`check_matrix.py` / `check_headings.py`:** automated checks over a batch of test documents.

---

## 7. Publishing, versions and the sandbox

- **Publishing without the add-in:**
  1. Upload the .docx as a ContentVersion with `Title = UploadedFromWord`, `FirstPublishLocationId = <template Id>`.
  2. Set the template's `x360dc__Active_Version_Id__c` to the new version, and `x360dc__Object_Query__c` if needed.
  3. Download it back and compare bytes.
- **Back up the template record before every publish** (active version + query) so you can roll back with one update.
- **Use a scratch template** (a separate template record, named so it routes to the same Apex) to test risky changes such as images. A broken tag can make generation hang in "Draft" for everyone using the live template.
- **Template record settings:**
  - `IsActive` = true, or the generate button won't list it
  - `Document Type` (PDF/Word)
  - `Document Name`: use plain-text fields; a hyperlink formula field puts HTML into the file name
- **Old versions:** clients may ask for only the active version to remain. Back each one up, then delete (they go to the Recycle Bin for 15 days).
- **Generate button:** a URL button on the object pointing to the launcher component with the template Id. Add it to the **Lightning record page's action list** (dynamic actions) *and* the page layouts. Some record pages may fail to deploy because of unrelated invalid filters; note those. After deploying, the button may take a minute to show (browser cache).
- **Everything written by the CLI shows as the authenticated user.** If that's someone else's login, tell them.

---

## 8. Checklist per document

- [ ] Target samples + their record Ids collected; changes the client wants listed
- [ ] Every source field mapped (direct / child loop / Apex), with caps, format and NA rules
- [ ] Tags validated against the org (exact case); Object Query regenerated and tested with a real record
- [ ] Apex data set (if needed) tested read-only, deployed, committed
- [ ] Scratch-tested; then live-published; old versions cleaned if requested
- [ ] Text diff vs target: every difference explained (bug fixed / data drift / agreed change)
- [ ] Same page count; no empty pages; no orphan headings; no split boxes; nothing clipped
- [ ] Edge-case records pass the automated checks
- [ ] Template active; document type and file name set; generate button on the record page
- [ ] Short change log (what differs from the old document and why) shared with the client
