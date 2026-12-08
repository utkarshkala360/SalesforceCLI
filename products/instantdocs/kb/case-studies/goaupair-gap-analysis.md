# Go Au Pair – Conga to 360 InstantDocs: Gap Analysis & Questions
2026-12-02 · Dhruv
## Summary
360 InstantDocs can replace Go Au Pair's "CCSA to EchoSign" Conga button. About half the button's job needs custom Apex around InstantDocs, not just templates. The button sits on `HFApp__c`. It builds one PDF from three templates (Cover Sheet, Child Care Services Agreement, Host Family Profile), stamps a date on the Account and sends the PDF to Adobe Sign for the Au Pair and the Host Parent to sign.
The scope is wider than the deck. Conga uses 5 more templates behind 7 buttons in this org (see Other Conga buttons); the parallel demo covers all 6 templates. Those 5 are simpler: no Adobe Sign, no photos.
Four items decided feasibility. The InstantDocs dev spec (wrappers, images and multi-document merge) settles two, and the demo leaves out a third:
**Adobe Sign text tags.** The CCSA contains tags such as `{{*Int_es_:signer1:initials}}`. InstantDocs reads `{ }` as its own tags, so these may break or print blank.
**Three documents in one PDF.** Settled: the package's `{:appendPdf X360ID.key}` tag splices a PDF into the output, so the cover sheet PDF is added as it is, and one run gives one PDF.
**Sending to Adobe Sign.** Not in the demo: the demo generates the documents only. The PDF keeps the Adobe Sign tags, so the send step can follow later. Decided: signing stays on Adobe Sign. In the QA sandbox, InstantDocs runs in parallel with Conga for a demonstration: nothing Conga-related is removed or changed, and new InstantDocs buttons sit next to the Conga ones. Everything must work exactly as it does with Conga today: same output, same Adobe Sign agreement settings (recipients, message, reminders, signature type, data mapping) and the same clicks for the user. Demo priority: generate all 6 documents; the Adobe Sign send comes after the demo.
**Photos.** The Host Family Profile shows family photos stored as Salesforce files. Settled: the package's image tag `{#Pages(X360ID.key)}{%page}{/}` takes a Salesforce file Id directly, so no public link is needed.
Sources reviewed: the customer's deck `CongaConfig_v1.0_261201_dlk.pptx` (9 slides) and one signed sample, a 33-page CCSA package from November 2026.
## Current Conga setup
Everything runs from one custom link, `CCSA_to_EchoSign_Link` (label "CCSA to EchoSign") on `HFApp__c`. The customer says every line of it matters. Each line is listed below.
| Conga parameter | Value in the link | What it does |
|---|---|---|
| `Id` | `HFApp__c.Id` | Starting record |
| `DC` / `DCL` | Blocked when `Conga_CCSA_Button_Val__c` = 4 | Shows the error: Opportunity must be at Pending Match, Preliminary Placement or Placement; HF Favorite field filled; all Critical Field Audits reviewed |
| `reportid` ×8 | Parents, Children, AccountInfo, AccountFiles, Infants, EduCare, SpecialCare, AccountFiles2 — filter `fv0` = `HFApp__c.AccountId__c` | Child data for the documents. Example (Parents): Account ID = X, IsDeleted = False, Inactive Dt = blank; about 30 contact columns |
| `reportid` ×1 | Country — filter `fv0` = `HFApp__c.Host_Family_OpportunityId__c` | Child data filtered by the Opportunity |
| `templateid` | `a2b…qXmY`, `a2b…qXmT`, `a2b…qXmJ` | Cover Sheet (CMT-00012, `CoverSheet_CCSA_v1.0_150202_dlk.pdf`) → CCSA (CMT-00011, `CCSA_v15.8_250820_awk_clean.docx`) → Host Family Profile (CMT-00010, `GAP_HFP.docx`), merged in that order |
| `MFTSId0` / `MFTS0` / `MFTSValue0` / `UF0` | Account → `Dt_Time_CCSA_EchoSign_Lst_Generated__c` = NOW | Stamps the date and time on the Account on every click |
| `AWD`, `FP0`, `DS7` | 1, 1, 4 | FP0 = PDF output. AWD and DS7 = 4: to be confirmed by running the button |
| `OFN` | Child Care Services Agreement | Output file name |
| `ESVisible` | 1 | Makes Adobe eSign the Conga action (Conga docs). What the user sees after clicking is to be confirmed by running the button |
| `QVar0` → `ESRecipient2` | CMQ-0010: `SELECT ContactId FROM OpportunityContactRole WHERE OpportunityId = '{pv0}' AND IsPrimary = TRUE` | Host Parent = signer 2 |
| `QVar1` → `ESRecipient1` | CMQ-0011: `SELECT ContactId FROM OpportunityContactRole WHERE OpportunityId = '{pv0}' AND Role = 'Au Pair'` | Au Pair = signer 1 |
| `ESAgreementName` | Child Care Services Agreement for {Account name} {Opportunity number} | Agreement name |
| `ESMessage` | Fixed text + Account name + `<email>` + Opportunity owner | Email to signers |
| `ESDataMappingId` | `a2140000000Jh4d` | Maps signed form values back to Salesforce |
| `ESOpportunityid` / `ESAccountid` | From HFApp | Links the agreement to records |
| `ESCustomField` / `Value` | `Document_Type__c` = CCSA_MCF (HFS-210) | Custom field on the agreement |
| `ESRemindRecipient` / `ESSignatureType` | 3 / 2 | Reminder schedule and e-signature type |

In the sample, the CCSA carries Adobe Sign tags for initials on every page, signatures, names and dates. Its footer also has a Conga tag that prints the template version.
## Gap analysis
Every part of the Conga button can be rebuilt; 4 of the 17 items need new Apex or a proof test first. Findings below come from the QA sandbox (read-only, 2 Dec 2026). The sandbox already has 360 InstantDocs 1.28.3, Adobe Acrobat Sign 24.32 and Conga Composer 8.307 installed.
| # | Conga component (as found in the sandbox) | Can InstantDocs do it as-is? | Proposed approach | Effort |
|---|---|---|---|---|
| 1 | **Pre-check.** `Conga_CCSA_Button_Val__c` adds 1 for each of: Opportunity stage is Pending Match / Preliminary Placement / Placement; Account has 0 unreviewed critical field audits; `HFV090_FldAud_ToOffer__c` = 1; `HF_Au_Pair_Favorite__c` filled. Button runs only when the total is 4. | No pre-check in the launcher | Button or launcher checks the formula = 4 and shows the same error text | [Low] |
| 2 | **HFApp fields.** 93 `HFAPP_*` tags in the CCSA and 83 in the Host Family Profile, from `HFApp__c` and its lookups | Yes: base object fields and parent lookups | Rename each tag to its API name; build the Object Query | [Medium] |
| 3 | **AccountInfo report.** Account addresses (billing, shipping, secondary), phone, 9 tab statuses, `Conga_Message_HF_Override__c` | Yes: parent fields through `Account__c` | Plain tags such as `{Account__r.BillingStreet}` | [Low] |
| 4 | **Children, Infants, EduCare, SpecialCare reports.** `Children__c` where `Host_Family__c` = Account and `isDeleted__c` = False; Infants age ≤ 2, EduCare age 3–5, SpecialCare = Yes. 40 child columns incl. 3 medications, pharmacies and physicians | No: these are children of the Account, not of `HFApp__c` | Apex data set: one query, four filtered lists, same filters | [Medium] |
| 5 | **Parents report.** Contacts on the Account, `IsDeleted__c` = False, `Inactive_Date__c` blank; 32 columns | No, same reason | Apex data set list | [Low] |
| 6 | **Photos (AccountFiles, AccountFiles2).** `Account_Files__c` by category (Family, Family Home, Au Pair Bedroom/Bathroom; Children, Parents, Other), grouped by category, image width 200. The URL `Conga_File_URL__c` is a Salesforce file preview link | Images work, but the engine must download the picture; a Salesforce file link needs a logged-in session | Wrapper passes each photo's file Id (from `ContentVersionId__c`) to `{#Pages(X360ID.key)}{%page}{/}`, grouped by category like Conga | [High] |
| 7 | **Hide empty tables and checkboxes** (`TableHide`, `CHECKBOX`) | Yes: inverted sections `{^list}` and conditional text | Rebuild in the template | [Low] |
| 8 | **Country report** (Opportunity → placed Au Pair country) | — | Not used by either template; the country prints from `HFAPP_FAVORITE_AP_COUNTRY`. Confirm and drop | [To confirm] |
| 9 | **Adobe Sign tags.** 17 in the CCSA (initials on every page, 2 signatures, 2 names, 2 dates, version field), 2 in the Profile. They use `{{ }}`, the same as InstantDocs' `{ }` tags | Risk: the engine may read them as its own tags | Print each tag as plain text from a data value; prove in a scratch test before the build | [High] |
| 10 | **Cover sheet.** 1-page static PDF, no merge fields | Templates must be Word | Append the PDF as it is with `{:appendPdf}`; no rebuild | [Low] |
| 11 | **Three documents → one PDF** in the order Cover, CCSA, Profile | One template makes one document | Cover PDF appended with `{:appendPdf}`; CCSA and Profile (both on HFApp) in one template fed by the wrapper → one PDF. Keep a separate Profile template if the community "basic bundle" still needs it | [Medium] |
| 12 | **Word fields in headers/footers** (FILENAME, DATE, PAGE) | FILENAME would print the generated file name, not the template version | Replace FILENAME with fixed text; keep PAGE/NUMPAGES | [Low] |
| 13 | **Date stamp.** Account `Dt_Time_CCSA_EchoSign_Lst_Generated__c` = now, every click | No | One line in the Apex that runs the button | [Low] |
| 14 | **File name** "Child Care Services Agreement" | Yes: template Document Name | Set on the template | [Low] |
| 15 | **Adobe Sign send.** Agreement name, message (with `<email>` and the Opportunity owner), signer 1 = contact role "Au Pair" (CMQ-0011), signer 2 = primary contact role (CMQ-0010), data mapping "CCSA", Opportunity and Account links, `Document_Type__c` = CCSA_MCF (HFS-210), 3 reminders, e-signature; whether the user sees a draft or it sends at once is to be confirmed | No: InstantDocs makes the PDF only | After the demo: Apex creates the Adobe Sign agreement with the PDF, recipients and fields | [High] |
| 16 | **Data mapping "CCSA"** writes signed values back to Salesforce | Handled by Adobe Sign | Set the mapping on the agreement; no rebuild | [Low] |
| 17 | **Vacation / Education table** (page 33 of the sample, from an Excel file) | Not part of the Conga button | Ask where it comes from | [To confirm] |

## Other Conga buttons in this org
Besides the CCSA, Conga runs 5 templates behind 7 buttons that are on page layouts today. All stay untouched in this sandbox; InstantDocs versions would be added beside them. None of them uses Adobe Sign, so they are simpler than the CCSA. No Apex, Visualforce or trigger calls Conga; everything runs through these buttons.
| Button (object) | Template | Data it uses | Build notes | Effort |
|---|---|---|---|---|
| Transition Cover Sheet, Classic + Lightning versions (Opportunity) | CMT-00014 `TransitionCoverSheet.docx`, 41 fields, 3 repeating tables | APTran: Au Pair contact role on this Opportunity, 32 columns. APTranEarlyT: the same Au Pair's other Opportunities at "Closed - Early Termination", by end date. Children of the Account | APTranEarlyT and Children reach beyond one child level: Apex data set | [Medium] |
| Support Letter, Classic + Lightning (Opportunity) | CMT-00057 `SupportLetter_Conga_v1.4_230526_mmr.docx`, 8 fields, no tables | Opportunity, Account address, placed Au Pair, today's date | Plain template | [Low] |
| Generate Label(s) (Success Workshop) | CMT-00054 `ThankYou_Card_CongaList_v1.3_191031_pbb.docx` | Contacts linked to the workshop, sorted by name; 7 columns | Mailing labels: one label per contact in a fixed grid; must line up with the label sheets they print on | [Medium] |
| Generate Name Tag(s) (Success Workshop) | CMT-00055 `NameTagCongaTemplate_v1.2_191107_pbb.docx` | Opportunities on the workshop with contact role Au Pair; 10 columns | Name tag grid, same alignment concern as labels | [Medium] |
| Generate Support Letters (Success Workshop) | CMT-00056 `GAP.LH.Top_v1.3.docx` | Same as Name Tags | One letter per Au Pair in one file, each on a new page | [Medium] |
| Not on any layout: CCSA to EchoSign (old), HF Profile and CCSA, Host Family Profile, Send to EchoSign (Opportunity) | CMT-00010/11/13 | — | Left as they are. CMT-00013 "CCSA Incomplete Instructions" is used only by one of these; no InstantDocs version unless asked | [To confirm] |

All 7 buttons save a PDF (`FP0=1`); the Workshop links carry a date-stamp setting that is switched off (`UF0=0`). Several use `SC0`/`SC1=Chatter` and `DS7=3`, which we must confirm by running each button once in QA. New InstantDocs buttons will be Lightning buttons placed next to the Conga ones.
## Risks to prove first
Four scratch-template tests in the QA sandbox decide the design. None of them changes anything the customer uses.
| Test | What we check | Fallback that keeps behaviour identical |
|---|---|---|
| Adobe Sign tags | The template prints `{{*Int_es_:signer1:initials}}` and `{{AP1SigA_es_:signer1:signature}}` unchanged, so the PDF stays ready for Adobe Sign | The wrapper supplies each tag as plain text |
| Cover sheet first | `{:appendPdf X360ID.coverSheet}` at the top of the template puts the cover on page 1 | Generate CCSA + Profile first, then a one-page template that only appends the cover, then that PDF |
| Photos | `{#Pages(X360ID.key)}{%page}{/}` shows each photo, in a repeating table grouped by category | One key per photo slot |
| Async run | `dispatch` runs in the background; Apex waits for `Completed` on the document record before the next step | None needed |

Other things to watch:
The Children list has 40 columns, including medications. Field-level security may hide some for the running user.
`Account_Files__c` photo URLs use `$User.Environment_SFDC_Instance__c`, so the link depends on who clicks.
The CCSA template has 13 older attachments (v15.3 to v15.8); Conga uses the newest. We build from `CCSA_v15.8_250820_awk_clean.docx`.
`HFApp__c` has 53,982 records and 479 fields. The Object Query must list only fields the templates use.
Running in parallel: the InstantDocs CCSA button would write the same Account date field (`Dt_Time_CCSA_EchoSign_Lst_Generated__c`) and create Adobe Sign agreements, as Conga does. Both buttons' results then show on the same records.
## What else could break
The two most serious risks are real customer emails in the sandbox and an InstantDocs setup that has never been used here. Both can be handled before the first test. Findings come from read-only checks on 2 Dec 2026.
| Risk | What we found | How we avoid it |
|---|---|---|
| **Emails reach real families** | 74,055 contacts have real, unmasked emails. Recent QA Adobe Sign agreements went to gmail, aol and hotmail addresses | Low for the demo: we create no Adobe Sign agreements and send nothing. Before the Adobe Sign step, ask whether QA Adobe Sign is linked to their live account |
| **InstantDocs never used here** | Package 1.28.3 is installed, but there are 0 templates, 0 generated documents, and none of the custom classes we built for Hero (wrapper controller, button launcher) | Not needed: the package's global method `x360dc.DocumentGeneration.dispatch` is present here. We write a small Apex class per button that builds the wrapper and calls it, then run one scratch generation to prove the setup works |
| **Automation on shared records** | The date stamp updates the Account, which fires 3 Account triggers (incl. field-audit history when `FieldAudit__c` = On) and 2 Account flows | Same as Conga today, but the demo runs it twice. Confirm the stamp field is not an audited field, or audit records could block the CCSA pre-check |
| **Apex limits** | The wrapper loads 40 child columns, parents and photos for one family | Pass photo file Ids, not image data, to stay under the 6 MB memory limit; test on the family with the most photos and children |
| **Look and page breaks** | Conga's PDF engine and InstantDocs' may set fonts and page breaks differently | Use fonts the engine has; compare page by page. A shifted page moves where Adobe Sign asks for initials |
| **Adobe Sign field sizes** | Adobe sizes each signature and initials box from its tag's text and font | Keep each tag in the same font and size as the Conga template |
| **Value formats** | Conga prints report formatting: dates like 11/17/26, checkboxes, multi-select values such as "Asian;White" | Format each value in the template or wrapper to match the Conga output |
| **Labels and name tags** | Printed on fixed label sheets | Match the sheet's grid exactly; test-print one sheet |
| **Page layouts change** | Our buttons go on the same layouts as the Conga buttons (HFApp, 3 Opportunity layouts, Workshop) | Conga buttons stay; adding ours is still a layout change that needs your OK. A deploy can also fail on unrelated broken metadata, as in Hero's org |
| **Community users** | HFApp, Opportunity and Workshop have LAR Community layouts; the Conga buttons are not on them | Keep ours off those layouts too |
| **Sandbox refresh** | A refresh from production wipes everything we add | Keep all code, templates and layout changes in our repo for redeploy |

## Questions for Go Au Pair
The sandbox answered most technical questions: report filters, both recipient queries, the button formula and the template files. These 11 remain. Running the Conga buttons is not needed: the deck, the sample PDF, the templates, the report definitions and Conga's saved outputs are enough.
**Scope**
The CCSA and Host Family Profile templates also build the "basic" PDF bundles shared with LARs and Au Pairs on the community. Is that process in scope too, and how is it started?
Page 33 of the sample is a Vacation / Education table from an Excel file (`ApxA_PT_v26.8_….xlsx`). Found in QA: staff (e.g. [GAP staff 1], [GAP staff 2]) fill an Excel workbook per placement and attach it as a PDF to the Adobe Sign agreement days after the Conga run; Conga never generates it. Should InstantDocs build it automatically in the Adobe Sign phase? If so, please share the workbook so we can copy its calculations.
The Country report is in the Conga link, but neither template uses it. Can we drop it?
**Templates**
Are `CCSA_v15.8_250820_awk_clean.docx` (Aug 2025) and `GAP_HFP.docx` (Apr 2021) the current versions? Any wording changes planned?
Family photos need a link the document engine can read. Is a time-limited public link acceptable for these photos?
Which label and name-tag sheets do you print the Workshop labels and name tags on (brand and product number)?
**Adobe Sign**
Which profiles use the button? We need this for access and the photo links.
**Testing and go-live**
Please name 3 to 5 HFApp records in QA covering: an infant, an EduCare child, a special-care child, no photos, and two host parents. Conga output PDFs for the same records help us compare.
Who signs off on the output, and is there a target go-live date?
How do changes reach production (change sets, a pipeline, or our team)?
Conga did not save outputs for the Transition Cover Sheet, Labels, Name Tags and Workshop Support Letters in QA. Could you share one recent PDF of each? (CCSA and Support Letter outputs are already in the sandbox.)
## Next steps
Send the 11 questions above to Go Au Pair.
Run the four scratch tests in the QA sandbox; write results into this doc.
Build the Apex data set (Parents, Children, Infants, EduCare, SpecialCare, photos) with the report filters as listed.
Convert the cover sheet, CCSA and Host Family Profile into one InstantDocs template; rename about 330 Conga tags.
Build the CCSA button: pre-check, then generate. The Adobe Sign send follows after the demo. Then build the 5 other templates and their buttons on Opportunity and Success Workshop.
Compare our PDFs page by page with Conga's saved outputs for the same records, and fix differences.
Demo in QA: run the Conga and InstantDocs buttons on the same records and compare the outputs side by side. Production plans come after the demo.
Nothing has been changed in the customer's sandbox so far; all findings above come from read-only queries.
## Build status (2 Dec 2026)
All 6 documents run in the QA sandbox next to Conga; Conga is untouched. Adobe Sign send and the Account date stamp are not in this phase.
| Button (users click) | Where | Result in QA |
|---|---|---|
| 360 CCSA (InstantDocs) | HF App, actions menu | Cover + CCSA + Host Family Profile with photos, one PDF, about 45 s |
| 360 Transition Cover Sheet (InstantDocs) | Opportunity, Custom Links | Generated, about 25 s |
| 360 Support Letter (InstantDocs) | Opportunity, Custom Links | Same text as Conga's saved output (date differs) |
| 360 Labels / Name Tags / Support Letters (InstantDocs) | Success Workshop, actions menu | Generated: 4, 5 and 28 pages for a 28-person workshop |

Findings during the build: the Vacation/Education pro-rata page is attached by staff in Adobe Sign, not generated by Conga; large original photos crash the renderer, so 720x480 previews are used, as Conga did; the cover sheet lookup now works for any user. Code, templates and rebuild steps are saved in the local repo `Downloads\New Customer Onboarding\build` (README.md).
Open: Apex test classes before production; CCSA on more families; Files related list on HF App and Workshop layouts (proposed).