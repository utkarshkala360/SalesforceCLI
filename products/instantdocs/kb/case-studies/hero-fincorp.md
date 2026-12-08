# Case study: Hero FinCorp (Conga → 360 InstantDocs, exact parity)

**Client:** Hero FinCorp (NBFC, India), moving off Conga · **Org:** UAT sandbox `hfclcorp--hfcuat` (CLI alias
`HeroUAT2`) · **Dates:** 28–29 Nov 2026 · **Package:** x360dc 1.28.3 · **360 lead:** Yash (built the existing
`InstantDocsCustomDocController`) · **Client reviewers:** Hero IT, who reject even tiny layout differences.

**Result:** UBL Loan Agreement (eSign) matched Conga word for word over 30 pages, except the 3 changes Hero asked for.
All 17 Hero observations were closed. Both LAP Application Forms (Entity, Individual) were live with Apex data,
photos and a "Generate LAP Application" button, and were checked on a 13- and a 14-loan test matrix.

Full log: `session-log/part1-hero-loan-agreement.md`, `session-log/part2-hero-lap-app-forms.md`. Code and build
scripts: `../reference-implementation/hero/`. Runbook written at the end: `../source-docs/hero-runbook-conga-to-instantdocs.md`.

## 1. Situation

- Hero had ~196 Conga templates. The team was moving them one by one. The first ones (App Form, Loan Agreement)
  went back and forth with Hero IT.
- Templates are filled by the existing controller `InstantDocsCustomDocController.generateDocument` (a custom
  button). It routes by template name to a wrapper builder and sends `listOfWrapper` to
  `x360dc.DocumentGeneration.dispatch`.
- The CLI was logged in as **Yash's** user, so every write showed under Yash's name.
- Standing rule from the user: Hero org read-only unless explicitly asked. Every publish and deploy below was a
  separate explicit request.

## 2. Loan Agreement UBL (eSign): v2 → v16

| Versions | What changed | Why |
|---|---|---|
| v2–v5 (local) | B1–B5 template fixes (repayment loop newest 1, internal-closure loop, 5 stray `" >"" "` fragments); P1–P5 parity (₹ and "INR"/"only" spacing, caps, address field) | Comparison with Conga's sample and its Word source; a Word report `LA_UBL_Conga_vs_InstantDocs.docx` for the user |
| v6 | Every value from Salesforce: X360ID keys `authorizedSignatories`, `coApplicants`, `coBorrower0..4`, `bankingSummary`, `borrowerAddress` with Conga's NA fallbacks | Base object `Credit_Facility__c` can't reach the Opportunity's child lists (gaps A1–A6) |
| v7–v10 | Blank page 3, 1638 pt space in the Stamp Duty row, 73 spacer lines on the back cover, rotated APR watermark text boxes, header padding | Word for the web paginated differently from desktop Word |
| v11 | Clause "17.15" → "18.15" (typo also in Conga) | Hero asked |
| v12–v13 | Borrower name from `AccountName__c` with caps (the sanction-letter name field held a person); KFS address by preferred address type | Observations: wrong borrower name, blank address |
| v14 | KFS co-borrower boxes; "To Hero" address in Schedules III/IV | Observations; **published via CLI** at the user's request (the Word add-in didn't work on the user's machine) |
| Apex | `InstantDocsCustomDocController_loanKit_patch.cls`: signatories (active, primary applicant, SNo), co-applicants with NA rules, C0–C4 slots, borrower address by type, bank names | **Deployed via CLI** at the user's request, after a retrieve + commit of Yash's original |
| v15 | Caps on co-borrower names, " %" spacing, 237 curly quotes stored as `w:sym` | The engine straightens curly quotes |
| v16 | Nodal officer details as in the Manual agreement (title Mr.), Schedule III/IV address back to the 3-line registered office | Hero's latest instruction; the Manual LA got the same title change |

**Final check:** DocGen-00113 for [borrower co. A] has 30 pages. Its text is identical to Conga's except 18.15 and
the two requested address changes. "All fields mapped?" was answered with a table of ~60 Conga fields → tags →
sources. Paths without data on that loan (closure, company co-applicant) were proven by wrapper output.

## 3. LAP Application Forms (Entity + Individual), 29 Nov

- Conga originals were **in the org** (Conga templates CMT-00121/00122, launcher `LAPIC_GenerateAppForm`, query Ids
  in custom metadata), and Conga outputs were Attachments on loans (no Individual sample existed).
- A data-set class `LAPAppFormEntityDataSet` existed but was never routed → routed in the controller (template name
  contains "app form" + "lap"), plus `applicantAddress`.
- Tag case must equal the API name, or the value prints blank. The add-in-generated Object Query missed fields →
  rebuilt with `make_query.py`.
- Scratch template image tests: `%Img` works with record fields and **top-level** X360ID values, not inside loops or
  text boxes. Filters on the managed files relationship fail ("Multi error"). Photos were first dropped ("skip image
  and test everything else"), then added back with top-level keys: applicant photo + 5 co-applicant/guarantor
  slots, each in a floating table.
- A 13-loan test matrix with an automated checker (`check_matrix.py`): no leftover tags; names, PAN and application
  number correct; row counts; blank forms when a list is empty; formats. Diffed against Conga's PDFs page by page.
- Button "Generate LAP Application" (WebLink) on 3 Lightning record pages and 7 layouts. One page wouldn't deploy
  because of an unrelated broken filter ("ABB STP"); reported.
- After the demo: unmasked mobile numbers, address from the OVD and communication address records with the PIN in the
  PIN box, missing co-applicant address blocks, driving-licence date padding, headings kept with their blocks (v9).
  Old template versions removed after backup (Recycle Bin + local copies). Re-checked on 14 loans.

## 4. What went wrong and what it taught us

| Problem | Lesson (now a rule in the skill) |
|---|---|
| The active Salesforce version was the **original** template; reviews and previews used it | Always download and check the active version first |
| Word add-in **Preview** rendered the old template into the user's open OneDrive copy (twice) | Never judge or fix in a document the add-in previews into; generate through the button |
| Word for the web: extra pages, giant table row, missing watermark | Scan for absurd `w:sz`, spacer paragraphs, rotated text boxes; check in the client's viewer |
| A colleague edited the same controller in Setup during the work | Retrieve + diff right before every deploy; commit both |
| CLI writes showed as a colleague | Say whose login the CLI uses before the first write |
| Conga printed **blank** forms for empty lists; V5 had removed them | Reproduce what the samples show; don't port `RowCount=0` hiders blindly |
| Name fields: `Guarantor_Co_Applicant__c.Name` is an auto-number; the sanction-letter name field held a person | Check field contents in the data, not just labels |
| `filter:` in loops fails; X360ID loops inside `__r` loops fail | Engine rules (`../references/03-engine-rules.md`) |

## 5. Hero-specific facts worth keeping

- Base objects: App Forms on Opportunity; Loan Agreement on `Credit_Facility__c` (one per UBL loan).
- Only parent + one child level; `Account.Name` doesn't merge for these accounts (use a name field/formula).
- Conga's logic source for the Loan Kit was the Apex URL builder `GenerateLoanKitController_UBL`, not the query docs.
- Regional-language KFS depends on fonts on the render server, and BHR (PowerPoint with charts) can't be a Word
  template as-is. Both were raised as scope questions.
