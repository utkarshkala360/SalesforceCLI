# Hero Fin: InstantDocs template map, sandbox → prod

Pulled 2026-12-17 from `x360dc__Template__c` in Hero Fin - Sandbox (27 templates) and Hero Fin - Prod (7 templates).
A pair is matched on Document Name, SObject, the four query fields and the active file (`ContentVersion.Checksum` of `x360dc__Active_Version_Id__c`).
Raw pulls: `workspace/{sandbox,prod}-hero-fin/instantdocs/org/templates.json` and `active-versions.json` (git-ignored).

## Prod templates and their sandbox source

| #   | Prod template (Id)                               | Sandbox template (Id)                              | Object             | Queries                                                                                                                                                            | Active file                                                         | Status           |
| --- | ------------------------------------------------ | -------------------------------------------------- | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------- | ---------------- |
| 1   | APP Form Entity V2-HFCL (`a4kOr00000007uLIAQ`)   | APP Form Entity V2-HFCL UBL (`a4mBg0000002A6XIAU`) | Opportunity        | same                                                                                                                                                               | identical                                                           | ✅ In sync       |
| 2   | App Form Individual V3 (`a4kOr00000007r7IAA`)    | App Form Individual V3 UBL (`a4mBg00000029f7IAA`)  | Opportunity        | same                                                                                                                                                               | identical                                                           | ✅ In sync       |
| 3   | Manual UBL Loan Agreement (`a4kOr00000007xZIAQ`) | Manual UBL Loan Agreement (`a4mBg00000029yTIAQ`)   | Opportunity        | same                                                                                                                                                               | identical                                                           | ✅ In sync       |
| 4   | App Form Individual LAP (`a4kOr00000008IXIAY`)   | App Form Individual LAP (`a4mBg0000002A05IAE`)     | Opportunity        | same                                                                                                                                                               | differs: sandbox file 2026-12-08 (293 KB), prod 2026-12-03 (8.0 MB) | ⚠️ Sandbox newer |
| 5   | LAP App Form Entity (`a4kOr00000008K9IAI`)       | LAP App Form Entity (`a4mBg00000029tdIAA`)         | Opportunity        | same                                                                                                                                                               | differs: sandbox file 2026-12-08 (334 KB), prod 2026-12-03 (1.4 MB) | ⚠️ Sandbox newer |
| 6   | KFS Final (`a4kOr00000007vxIAA`)                 | KFS Final UBL (`a4mBg0000002A3JIAU`)               | Opportunity        | same; Document Type prod `DOC`, sandbox `DOCX`                                                                                                                     | differs: prod file 2026-11-30, sandbox 2026-11-29                   | ⚠️ Prod newer    |
| 7   | Loan Agreement - UBL (`a4kOr00000007zBIAQ`)      | Loan Agreement - UBL (`a4mBg00000029iLIAQ`)        | Credit_Facility__c | prod adds `LAN_number_for_Internal_Closure__c`, `Total_O_s_Amount_for_Closure__c` to the `Internal_Closures__r` subquery; Document Type prod `DOC`, sandbox `DOCX` | differs: prod file 2026-11-30, sandbox 2026-11-29                   | ⚠️ Prod newer    |

Names on prod drop the "UBL" suffix for rows 1, 2 and 6.

## Sandbox-only templates (not in prod)

Active in sandbox:

- ACKO (Insurance__c)
- Aditya Birla (Insurance__c)
- Credit Disbursal Memo (Credit_Facility__c, XLSX)
- HDFC Life Insurance Doc UBL (Insurance__c)
- ICICI Pru Life Insurance UBL (Insurance__c)
- LAP_HDFCLife Insurance (Insurance__c)
- LAP_IciciLombard Insurance (Insurance__c)
- LAP_ICICIPru Insurance (Insurance__c)
- LAP_KotakLifeInsurance (Insurance__c)
- LAPCreditFacilityAgreement (Credit_Facility__c)
- UBL_Kotak Life Insurance (Insurance__c)

Inactive in sandbox (old drafts and tests): App Form Entity LAP, App Form Entity UBL, App Form Individual, App Form Individual V3 - Corporate, Custom Wrapper table, KFS ULB, KFS_SmartDocs_v3, UBLAPPFORMENTITY, ZZ SCRATCH App Form LAP Img Test - delete.
