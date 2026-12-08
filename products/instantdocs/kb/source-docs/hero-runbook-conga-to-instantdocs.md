# Conga → InstantDocs: how to migrate a Hero template to exact parity

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

This runbook is distilled from the UBL **Loan Agreement (eSign)** migration. That migration finished on 2026-11-29: template v15 and generated document DocGen-00113 match the Conga [borrower co. A] output word for word over 30 pages, and all 17 Hero observations are closed.

Use it for every other Conga document in `Downloads\Archive\`:
- App Form Individual and Entity
- KFS
- Loan Agreement (manual)
- BO Declaration
- Insurance ×4
- BHR ×5 (PowerPoint, see §10)

Read it together with `Downloads\Hero_SmartDocs_Template_Playbook.md`. Where the two disagree, the live org wins, then this file. The reference implementation is in `Downloads\Hero Loan Agreement Review\`:
- `build_la_v2.py` … `build_la_v15.py`
- `apex\InstantDocsCustomDocController_loanKit_patch.cls`
- `apex\hero_apex_repo` (git)
- `publish_log\`

---

## 0. Ground rules (read before touching anything)

| Rule | Detail |
|---|---|
| The org is read-only by default | HeroUAT2 (`hfclcorp--hfcuat`, alias `HeroUAT2`) can be queried freely. Every write needs Dhruv to say so explicitly **for that action**: deploys, template uploads, record edits, `generateDocument` runs, add-in Preview/Publish. Approval for one action does not carry over to the next. |
| Who the writes show as | The CLI is authorised as **<email>**, so every write shows Yash as the author. Tell Yash whenever his controller or a template changes. |
| Which org | App Form and Loan Agreement: `HeroUAT2`. KFS/Loan Kit originals: `hfclretail--hfcuat`. Never `myorg`. Sandbox only. |
| No new fields | Don't create Salesforce fields. Use what exists, or build the value in Apex. |
| Git before deploy | Retrieve the class, commit the original, commit the change, then deploy. |
| The add-in | Never click **Publish**, **Update Template** or **Activate** in the Word add-in unless asked. Its Preview renders *into* the open document and can overwrite a good copy (see §9). |
| `sf` path | `"%APPDATA%\npm\sf.cmd"`. It is not on the bash PATH, so call it from PowerShell. |

---

## 1. Collect the inputs for one document

1. **The Conga template**, `.docx` from `Downloads\Archive\`. The archive copy can be **older** than what produced the sample PDFs, so treat the sample PDF as the layout truth.
2. **A Conga sample PDF** for a real loan. Note the loan number and find the record (e.g. `Loan_No__c = 189563`, not the Name).
3. **The Conga query set** (Conga Queries docx). Every `TableStart:Alias` in the template maps to one query alias. Some aliases are defined only in the **launcher Apex** (the URL builder, e.g. `GenerateLoanKitController_UBL`). Retrieve it and read the `&QueryId=[Alias]…?pv0=…` parameters, because that's where row filters like RecordType, Type, IsActive and primary applicant live.
4. **The existing InstantDocs template** in Salesforce: `x360dc__Template__c` (Name, `x360dc__SObject_Name__c`, `x360dc__Active_Version_Id__c`, `x360dc__Object_Query__c`).
   - Download the **active** version first and diff it against what you think is live. The Loan Agreement's active version was secretly the *original* template, and that alone explained half the observations.
     ```
     sf api request rest "services/data/v62.0/sobjects/ContentVersion/<id>/VersionData" -o HeroUAT2 --stream-to-file active.docx
     ```
     Don't put a leading `/` before `services`; with it the call returns NOT_FOUND.
5. **Hero's observations file**, if one exists. Check *which template version* each screenshot comes from (old addresses and file size give it away) before chasing it.

Make a working folder `Downloads\Hero <Doc> Review\` holding `build_<doc>_vN.py`, `apex\` and `publish_log\`.

---

## 2. Extract every Conga field

Produce a table with one row per merge field: **Conga group/alias → Conga field → formatting switch → sample-PDF value**.

- Scan `document.xml` *and* every `header*.xml`/`footer*.xml` for `MERGEFIELD`, `TableStart:`/`TableEnd:` and `{{…}}`.
- Record the switches: `\* Upper` must become caps in our template, and `\# "#,##0.00"` must match number formats.
- Record Conga's quirks and reproduce them literally. In the Loan Agreement:
  - the internal-closure row's S.No is a hard-coded `3`
  - clause "17.15" was a typo for 18.15, which Hero asked us to fix
  - the borrower address is *not* uppercased, but the co-borrower box address *is*
- Record what Conga prints for **zero rows**. It usually prints the blank table or "NA", so don't remove blank tables (playbook rule: no RowCount=0 hiders).

---

## 3. Decide where each field comes from

The base object is the template's `x360dc__SObject_Name__c`: Opportunity for the App Form, `Credit_Facility__c` for the Loan Agreement and KFS. Then sort every field into one of three paths:

| Path | Use when | Syntax |
|---|---|---|
| **A. Direct / lookup** | A field on the base record or a parent up the lookup chain | `{Credit_Application__r.Account.PAN__c}` |
| **B. One child level** | A child list of the base record, no filter beyond what the template can do | `{#Internal_Closures__r}…{/Internal_Closures__r}` (also add the subquery to `x360dc__Object_Query__c`) |
| **C. X360ID wrapper (Apex)** | Anything else: grandchildren, children of a *different* record, Conga filters (RecordType, primary applicant, active), numbering (`ROW_NUMBER`), fixed slots (C0–C4), "pick the address of type X", NA substitution | `{#X360ID.coApplicants}{SNo}. {CustomerName}{/X360ID.coApplicants}` |

Field rules learned the hard way:
- `Account.Name`, FirstName and LastName don't merge.
- `Name_for_sanction_letter__c` holds a **person's** name on entity loans. For the company name use `AccountName__c` (a formula on the Opportunity) plus caps.
- Lookups render the record Id, so use `__r.Name`.
- Check fill rates before choosing a field (`SELECT COUNT() … WHERE X != null`). `Communication_Address__c` was empty on all 498 UBL loans, and `Co_Applicant_Applicant__c` on 668 of 669 rows.
- Use `Customer__r.Type1__c` to tell Individual from Entity. PAN is `PAN__c` (`PAN__pc` is empty).
- Never nest an `{#X360ID.*}` loop inside an `{#…__r}` loop.
- `| filter:"isActive__c = true"` fails to compile. Put `{#isActive__c}…{/isActive__c}` inside the loop instead.
- `orderBy` and `limit` filters work, e.g. the newest repayment schedule only.
- Use a fallback when wrapper data may be absent (e.g. in the add-in Preview):
  `{#X360ID.k}{Field}{/X360ID.k}{^X360ID.k}{Direct.Fallback__c}{/X360ID.k}`

---

## 4. Build the template with chained, asserted scripts (never by hand)

For every version write `build_<doc>_vN.py <v(N-1).docx> <vN.docx>`, which applies a small set of labelled edits (K1, K2 …). See `build_la_v14.py` and `build_la_v15.py` for the pattern:

- Parse `word/document.xml` (and the headers) with **lxml**. Run it as `python script.py`, **not** `python -I`, or lxml isn't found.
- **Assert** each anchor exists exactly the expected number of times before editing, and fail loudly otherwise.
- Finish with global checks:
  - loops balanced (`{#` + `{^` == `{/`)
  - earlier fixes still present (no `w:val="3276"`, no `rot="19800000"`, no `" >"" "` leftovers …)
- Copy every other zip part unchanged.
- Render to PDF to check: `soffice --headless --convert-to pdf`, then look at the pages.
- The docstring says what each K-edit fixes and why (the observation number, the Conga evidence).

### Engine behaviours to design around

| Behaviour | Fix |
|---|---|
| The engine turns every **curly quote** in `w:t` into a straight quote | Store each curly quote as `<w:sym w:font="<run font>" w:char="201C"/>` in its own run. These survive generation (`build_la_v15.py` K14). |
| No uppercase filter | Put `<w:caps/>` in the tag run's `rPr`, in the right schema position (after rStyle/rFonts/b/i). |
| Number + unit spacing | Conga prints `21 % p.a.` and `₹ 5,00,000`, so copy the spacing exactly. |
| Tag split across runs | Make sure each `{tag}` sits inside one `w:t`, or the engine won't see it. |
| Wrapper values | Arrive as strings; `''` renders blank and `null` must never appear (Apex `str()` helper). |

### Word for the web hygiene (Hero reviews in the browser)

Desktop Word hides problems that Word for the web turns into extra pages. Check every template for:
- **absurd font sizes** in empty runs: one 1638 pt space (`w:sz=3276`) stretched a table row over 2.5 pages
- **long runs of empty spacer paragraphs** used for positioning: use one paragraph with `pageBreakBefore` and an exact line height instead
- **section breaks on their own empty paragraph**, and pages with bottom margin 0 plus a typed page number: give the page the standard section setup and put the page number in the footer
- **rotated text boxes** (`rot=`, VML `rotation:`), which the web doesn't draw: un-rotate them
- **header text boxes**, which can't be moved in the web: fix their position in the script

Compare page counts between desktop and web. A difference means one of the above.

---

## 5. Apex wrapper (path C)

All X360ID data comes from Yash's `InstantDocsCustomDocController`:
1. `generateDocument(recordId, templateId, docType)` calls `buildWrapperJsonForTemplate`.
2. That calls `resolveWrapperType(templateId)`, which routes by **template Name prefix** first (`loan agreement`, `kfs`, `credit disbursal memo`), then by template object (`TEMPLATE_OBJECT_WRAPPER_MAP`).
3. The result is passed as `listOfWrapper` to `x360dc.DocumentGeneration.dispatch`.

To add a document:
1. Retrieve and commit first:
   ```
   sf project retrieve start -m ApexClass:InstantDocsCustomDocController -o HeroUAT2
   git commit   # "original as retrieved <date>"
   ```
   Note its `LastModifiedDate`, because Yash edits it too.
2. Add a name prefix and a branch in `resolveWrapperType`/`buildWrapperJsonForTemplate`, or extend an existing builder. Keep every key the class already sends.
3. Write the builder in the class's own style:
   - `Map<String,String>` key→field-path maps
   - `queryRows(object, map, parentField, parentId, orderBy, limit)`
   - `WITH USER_MODE`
   - the `str()` helper
   - Reproduce Conga's filters, numbering (`SNo`), fixed slots (`X360ID.coBorrower0..4`, one list per slot, empty list means "NA" via `{^…}`) and NA rules (e.g. auth name/designation = `NA` for Individual co-applicants).
4. Test read-only, before and after the deploy:
   ```
   System.debug(InstantDocsCustomDocController.getWrapperJsonForTemplate('<recordId>','<templateId>'));
   ```
   Run it on several records (see §7).
5. Deploy, with approval only. Re-check that `LastModifiedDate` is unchanged, then:
   ```
   sf project deploy start --dry-run -m ApexClass:InstantDocsCustomDocController -o HeroUAT2 --test-level NoTestRun
   sf project deploy start          -m ApexClass:InstantDocsCustomDocController -o HeroUAT2 --test-level NoTestRun
   ```
   `deploy validate` rejects NoTestRun, so use `--dry-run`. Commit the patch.

The add-in **Preview never calls this controller**. X360ID blocks always look empty there. Only the custom button, or `generateDocument`, shows real wrapper data.

---

## 6. Publish the template via CLI (with approval)

The add-in may not work in Dhruv's Word app. This does the same thing:

1. **Back up** the current `x360dc__Active_Version_Id__c` and `x360dc__Object_Query__c` to `publish_log\template_backup_before_vN.json`.
2. **Upload** the file as a new ContentVersion on the template:
   ```json
   {"Title":"UploadedFromWord","PathOnClient":"WordDoc.docx",
    "FirstPublishLocationId":"<templateId>","VersionData":"<base64 of vN.docx>"}
   ```
   ```
   sf api request rest "services/data/v62.0/sobjects/ContentVersion" --method POST --body @cv.json -o HeroUAT2
   ```
3. **Activate** it, and extend the query if new fields or subqueries are used (old fields are kept):
   ```
   PATCH services/data/v62.0/sobjects/x360dc__Template__c/<templateId>
   {"x360dc__Active_Version_Id__c":"<new 068… id>","x360dc__Object_Query__c":"<query>"}
   ```
4. **Verify**: download the new version (§1.4) and confirm it is byte-identical to the local vN.
5. Log the ids in `publish_log\` and in memory.

To roll back, PATCH the previous version id and query from the backup.

---

## 7. Generate and compare against Conga

1. **Generate** the same loan as the Conga sample, with approval, as anonymous Apex:
   ```
   InstantDocsCustomDocController.generateDocument('<recordId>','<templateId>','DOCX');
   ```
2. **Poll** `x360dc__X360_Document_Manager__c` (Status, `Document_Version_Id__c`) for that template and record, then download the ContentVersion as `Generated_<loan>_vN_DocGen-xxxxx.docx` and convert it to PDF.
3. **Text diff.** Extract text from the Conga PDF and from ours (`pdftotext -layout`). Normalise whitespace, diff with difflib, and list every difference. The target is: no differences except changes Hero requested, each one named.
4. **Page count**: it must equal Conga's.
5. **Visual check** of the pages that carry data or layout: execution page, KFS, tables, schedules, back cover.
6. **Field audit table**: every Conga field from §2 → our tag → proven by (main loan, or which edge record).
7. **Edge records**. The sample loan never exercises everything. Find records with SOQL and run `getWrapperJsonForTemplate` (read-only) on loans with:
   - zero vs several co-applicants
   - an Individual vs a company co-applicant
   - more than 2 co-borrowers
   - an active internal closure (`Internal_Closure_Flag__c = 'Yes'`)
   - no preferred address

   Generate documents for them only when approved.

---

## 8. Close Hero's observations

Keep a table: **# → observation → root cause → fix (K-edit / Apex / data) → verified in DocGen-xxxxx**.

Typical root causes, in the order they turned up:
1. the active SF version wasn't the one we built
2. a wrong source field
3. data the template can't reach (needs the wrapper)
4. engine formatting (quotes, caps, spacing)
5. Word for the web layout
6. a real data gap in Salesforce. Report this one; don't paper over it (e.g. company co-applicants with a blank auth name).

---

## 9. Add-in and OneDrive pitfalls

- Preview renders **into the open document** and uses the **active Salesforce version**, not the open file. Previewing inside a fixed OneDrive copy overwrote it twice with the old template.
- "Continue to Preview" caches a snapshot. After edits, go Back and re-submit, or reopen the add-in. A Publish from the add-in uploaded that **stale snapshot**.
- The record picker searches by Name only and shows 5 results.
- In Word for the web, **Replace** with Match case off uppercases the replacement when the found text is all caps.
- Hero should review documents generated by the custom button, never add-in Previews.

---

## 10. Per-document notes for the remaining Conga docs

| Doc | Base object / route | Watch out for |
|---|---|---|
| App Form Individual / Entity | Opportunity, default wrapper (`ownedPropertyAddresses`, `accountAddresses`, `customerReferences`, `customerURL`) | Don't mix the Entity form into the Individual form. RO must show the name, not the Id. Conga prints blank guarantor/co-applicant/reference forms at 0 rows. The archive docx is older than the PDFs. V5 is local only, not uploaded. |
| KFS | `Credit_Facility__c`, Name prefix `kfs` → `buildKFSWrapperJson` | That builder filters `Credit_Facility__c WHERE Credit_Application__c = :creditFacilityId`, so check which Id it actually receives before relying on `X360ID.Disbursal_Date`. Reuse the Loan Agreement's KFS section fixes (borrower address, co-borrower boxes, ROI/APR spacing, caps). |
| Loan Agreement (manual) | `Credit_Facility__c`; a Name starting "Loan Agreement" gets the loan-kit wrapper automatically | Diff it against the eSign version first. Most K-edits (K1–K15) should carry over. |
| BO Declaration, Insurance ×4 | Check the template object | Short docs; mostly path A. Still check quotes, caps and web layout. |
| BHR ×5 | PowerPoint with native charts | Can't be a Word InstantDocs template as it is. Raise it with Yash before starting. |

---

## 11. Deliverables per document

- `build_<doc>_v2..vN.py` plus each `vN.docx`/`.pdf` (reproducible from the original)
- the Apex patch, committed in a git repo (original commit + change commit)
- `publish_log\` (backups, query, ContentVersion results)
- the generated sample `.docx`/`.pdf`, plus the text-diff and field-audit result
- the observations table (§8). Hero and Dhruv prefer **Word (.docx)** reports.
- a memory update in `project-hero-conga-instantdocs.md`
- a note to Yash for anything written under his user
