# Hero Fin Sandbox: InstantDocs org writes

Every write to Hero Fin - Sandbox for InstantDocs: what, Ids, when.

## 2026-12-17: UBL application forms, version UBL_VER 1.0/1226 (uploaded, NOT activated)

Source: "New Document" (UBL application form shared by Gautam). Changes in both forms: header version `UBL/Ver 3.1/0426` → `UBL_VER 1.0/1226`; subheading "UN-SECURED BUSINESS LOAN"; new sections K) Schedule of Charges, L) Feature of Unsecured Business Loan Facility, M) Benefits; Declaration replaced word for word (letters as in New Document); Notes replaced (old "For Fees…" note removed, 6 numbered notes). Merge tags unchanged, so the template queries are unchanged.

| Template                                         | New ContentVersion (not active)                                                                    | ContentDocument      | Active version (unchanged) |
| ------------------------------------------------ | -------------------------------------------------------------------------------------------------- | -------------------- | -------------------------- |
| APP Form Entity V2-HFCL UBL `a4mBg0000002A6XIAU` | `068Bg00000FAd7dIAD` "Application Form UBL - Entity - UBL_VER 1.0-1226 - 17-12-2026 15:49 IST"     | `069Bg00000F82aPIAR` | `068Bg00000F1l5uIAB`       |
| App Form Individual V3 UBL `a4mBg00000029f7IAA`  | `068Bg00000FAhnzIAD` "Application Form UBL - Individual - UBL_VER 1.0-1226 - 17-12-2026 15:49 IST" | `069Bg00000F87LaIAJ` | `068Bg00000F1l7WIAR`       |

Bytes verified after upload (MD5 matches). Template record backup: `backups/sandbox-hero-fin/instantdocs-templates/template-backup-ubl-2026-12-17_1549.json`.
To activate: set `x360dc__Active_Version_Id__c` to the new 068 Id. To roll back: set it back to the old Id above.

### 2026-12-17 16:59 IST: re-added (the user deleted the 15:49 uploads)

Same two files (MD5 unchanged), uploaded again, NOT activated. The 15:49 versions `068Bg00000FAd7dIAD` / `068Bg00000FAhnzIAD` no longer exist.

| Template                                         | New ContentVersion (not active)                                                                    | ContentDocument      | Active version (unchanged) |
| ------------------------------------------------ | -------------------------------------------------------------------------------------------------- | -------------------- | -------------------------- |
| APP Form Entity V2-HFCL UBL `a4mBg0000002A6XIAU` | `068Bg00000FAnEwIAL` "Application Form UBL - Entity - UBL_VER 1.0-1226 - 17-12-2026 16:59 IST"     | `069Bg00000F8CkwIAF` | `068Bg00000F1l5uIAB`       |
| App Form Individual V3 UBL `a4mBg00000029f7IAA`  | `068Bg00000FAoNtIAL` "Application Form UBL - Individual - UBL_VER 1.0-1226 - 17-12-2026 16:59 IST" | `069Bg00000F8DsHIAV` | `068Bg00000F1l7WIAR`       |

Template record backup: `backups/sandbox-hero-fin/instantdocs-templates/template-backup-ubl-2026-12-17_1659.json`.

## 2026-12-17: Opportunity list view "Test - InstantDocs" (Test_InstantDocs, `00BBg000006CcFlMAK`)

Private list view owned by Yash Bhatia (the CLI user), changed through the UI API (PATCH `ui-api/list-info/Opportunity/Test_InstantDocs`) so it shows only Opportunity `006Bg00000T9VzxIAF` (Rupa Teotia, UBL-189101).

- Before: scope "My loan applications", filter Account Name = "Rupa Teotia". This showed nothing: the record is owned by Piyush Soni, and its Account Name has a double space.
- After: scope "All loan applications", filter Application No.(Text) = `UBL-189101`. Verified: 1 record.
- Before-state backup: `workspace/sandbox-hero-fin/instantdocs/log/listview-Test_InstantDocs-before-*.json` (git-ignored).

## 2026-12-28: UBL Entity form, version UBL_Ver 1.0/0127 (uploaded, NOT activated) + query fields

Changes: see `ubl-v1.0-0127-changes.md` (review comments on the Conga PDF of UBL-188984, MSME lines in C/E/F, Nationality in G/H, Features/Benefits tables, new Declaration and Notes). Entity template only; Individual not changed.

| Template                                         | New ContentVersion (not active)                                                                | ContentDocument      | Active version (unchanged) |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------------- | -------------------- | -------------------------- |
| APP Form Entity V2-HFCL UBL `a4mBg0000002A6XIAU` | `068Bg00000FFul6IAD` "Application Form UBL - Entity - UBL_Ver 1.0-0127 - 28-12-2026 15:50 IST" | `069Bg00000FDNZwIAP` | `068Bg00000FAnEwIAL`       |

Bytes verified after upload (MD5 `b9051726a74de968a037da2606a1cc06` matches).
Template query (`x360dc__Object_Query__c`) updated, applies to whichever version is active (extra fields only): added `Account.MSME_Flag__c`, `Account.MSME_Classification__c`, and in the `Guarantor_Co_Applicants__r` subquery `Customer__r.MSME_Flag__c`, `Customer__r.MSME_Classification__c`, `Customer__r.Nationality__pc`. Tested on Opportunity `006Bg00000Stdv5IAB` before saving.
Template record backup (before): `backups/sandbox-hero-fin/instantdocs-templates/template-backup-entity-a4mBg-2A6X-2026-12-28_1550.json`.
To activate: set `x360dc__Active_Version_Id__c` to `068Bg00000FFul6IAD`. To roll back the query: restore it from the backup.

### 2026-12-28 15:55 IST: corrected Entity file + Individual form (uploaded, NOT activated)

The 15:50 Entity upload `068Bg00000FFul6IAD` has a layout bug: in the G/H guarantor data tables the new Nationality tab stop cancels the default tab stops, so "Gender*:" jumps to the right edge. **Do not activate it**; use `068Bg00000FFziTIAT`. Fixed by putting Nationality after spaces instead of a tab stop.

| Template                                         | New ContentVersion (not active)                                                                    | ContentDocument      | MD5                                | Active version (unchanged) |
| ------------------------------------------------ | -------------------------------------------------------------------------------------------------- | -------------------- | ---------------------------------- | -------------------------- |
| APP Form Entity V2-HFCL UBL `a4mBg0000002A6XIAU` | `068Bg00000FFziTIAT` "Application Form UBL - Entity - UBL_Ver 1.0-0127 - 28-12-2026 15:55 IST"     | `069Bg00000FDSU5IAP` | `bd7e339b93ac6de06d772367af7b95c2` | `068Bg00000FAnEwIAL`       |
| App Form Individual V3 UBL `a4mBg00000029f7IAA`  | `068Bg00000FFxdXIAT` "Application Form UBL - Individual - UBL_Ver 1.0-0127 - 28-12-2026 15:55 IST" | `069Bg00000FDQP9IAP` | `1edf7dde19f1328cf4cdc184229de5f1` | `068Bg00000FAoNtIAL`       |

Individual form: same changes as Entity except the Entity-only section C items (Constitution caps, Partnership line, Authorized Signatory labels). Its own section C gets the MSME line above "Udyam No" (space after each line in that box tightened 160 → 110 twips so page 1 still fits) and Nationality (`Account.Nationality__pc`) on the DOB/Gender line.
Individual template query updated: `Account.Nationality__pc`, `Account.MSME_Flag__c`, `Account.MSME_Classification__c`, and in the guarantor subquery `Customer__r.MSME_Flag__c`, `Customer__r.MSME_Classification__c`, `Customer__r.Nationality__pc`. Tested on `006Bg00000Stdv5IAB` before saving. Backup (before): `backups/sandbox-hero-fin/instantdocs-templates/template-backup-individual-a4mBg-29f7-2026-12-28_1555.json`.

**Entity query reverted by someone else:** at 15:53:34 IST (LastModifiedBy Yash Bhatia, the shared login) the Entity template was saved with exactly the pre-change query, probably from the Word add-in. The MSME/Nationality fields are NOT in the Entity query now.

### 2026-12-28 16:01 IST: r2 of both forms after the first test document (uploaded, NOT activated)

Test document `069Bg00000FDS99IAH` (Entity, RAVI INFRABUILD, generated 15:53 IST by Yogesh Dongre) showed: Un-Secured box not crossed, "Product Type*" under its box, Constitution not in capitals, Partnership/CIN label under its box, no gap above the signatory and Benefits tables, Declaration too small. Fixed in both forms where the item exists: Un-Secured printed as a fixed ☒ (UBL is always unsecured), Product Type padding reduced, caps on every run of the Constitution box, Partnership box moved right (x 3.8M → 4.2M EMU), space after "Authorized Signatory(1)/(2)" and the Benefits heading, Declaration at 8 pt like the Notes.

| Template                        | New ContentVersion (not active)                                                  | ContentDocument      | MD5                                |
| ------------------------------- | -------------------------------------------------------------------------------- | -------------------- | ---------------------------------- |
| Entity `a4mBg0000002A6XIAU`     | `068Bg00000FFwKpIAL` "… Entity - UBL_Ver 1.0-0127 r2 - 28-12-2026 16:01 IST"     | `069Bg00000FDP6RIAX` | `b60fdd1b5eccc6f38646bb19f3b85860` |
| Individual `a4mBg00000029f7IAA` | `068Bg00000FFzFSIA1` "… Individual - UBL_Ver 1.0-0127 r2 - 28-12-2026 16:01 IST" | `069Bg00000FDS14IAH` | `5f25de30a9222c239656c6567ea59d2f` |

Superseded, do not activate: Entity `068Bg00000FFul6IAD`, `068Bg00000FFziTIAT`; Individual `068Bg00000FFxdXIAT`.
Entity query: the 5 fields re-added at 16:01 IST (they had been overwritten at 15:53:34 IST, 16 s after the test document was generated, so generating/saving from the add-in appears to write its own copy of the query back).

### 2026-12-28 16:06 IST: superseded uploads deleted; r3 of both forms (uploaded, NOT activated)

Deleted (user approved; ContentDocument to the recycle bin): `069Bg00000FDNZwIAP` (Entity 15:50), `069Bg00000FDSU5IAP` (Entity 15:55), `069Bg00000FDQP9IAP` (Individual 15:55). None was active.

r3 = r2 + the section C fixes carried into the corporate guarantor sections E and F of both forms: Partnership/CIN/LLP label on one line with its box after it (box x 4.35M EMU, empty-form box shortened to stay inside the table), "Alternate Mobile No.*:" right-aligned to its box on the line above, Constitution value in capitals where it is printed as a value (E data table).

| Template                        | New ContentVersion (not active)                                                  | ContentDocument      | MD5                                |
| ------------------------------- | -------------------------------------------------------------------------------- | -------------------- | ---------------------------------- |
| Entity `a4mBg0000002A6XIAU`     | `068Bg00000FG03RIAT` "… Entity - UBL_Ver 1.0-0127 r3 - 28-12-2026 16:06 IST"     | `069Bg00000FDSsHIAX` | `7dc0fae472c3a7d46e3cd49315359774` |
| Individual `a4mBg00000029f7IAA` | `068Bg00000FFwBBIA1` "… Individual - UBL_Ver 1.0-0127 r3 - 28-12-2026 16:06 IST" | `069Bg00000FDOwnIAH` | `665dc026b6ee77e591b94b656e5e43aa` |

Superseded by r3 and deleted at the user's request (recycle bin): r2 Entity `068Bg00000FFwKpIAL` (doc `069Bg00000FDP6RIAX`), r2 Individual `068Bg00000FFzFSIA1` (doc `069Bg00000FDS14IAH`). Both queries checked at 16:06 IST: MSME/Nationality fields present.
