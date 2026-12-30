## 2026-12-10 · AFS "BASIC" rate = Basic Sale Value (excl. car park) ÷ SBA (prod)

Issue: on B-7861 (Century Kindle) the AFS printed BASIC 7979; the Quotation shows 7922.41. BASIC used Booking `Total_base_Rate_After_Discount__c` (= Quotation `Total_Base_Rate__c` − `Total_Discount_Applicable__c`); the rest of the cost sheet is built on `Basic_Sale_Vale_Excluding_Carpark__c`.
Customer confirmed the formula: BASIC = Financial Info `Basic_Sale_Vale_Excluding_Carpark__c` ÷ `SBA_Sq_Ft__c`, on all AFS documents.

Change in each template: `{Total_base_Rate_After_Discount__c}` → `{Financial_Info_s__r | calc:'Basic_Sale_Vale_Excluding_Carpark__c / SBA_Sq_Ft__c' | toFixed:2}`; both fields added to the Financial_Info_s__r sub-query of the Object Query.

| Template                      | Id                 | Old active version | New active version |
| ----------------------------- | ------------------ | ------------------ | ------------------ |
| AFS Century Kindle            | a4EOW000000iKJB2A2 | 068OW000014No6JYAS | 068OW000014bZDlYAM |
| AFS Century Mirai             | a4EOW000000iKKn2AM | 068OW000014OHrJYAW | 068OW000014bWClYAM |
| AFS Checklist_APT (2 cells)   | a4EOW000000iKHZ2A2 | 068OW0000143XnpYAE | 068OW000014beLTYAY |
| AFS Century Astoria           | a4EOW000000iKMP2A2 | 068OW000014NgVPYA0 | 068OW000014bJ12YAE |
| AFS Century Bliss             | a4EOW000000iKO12AM | 068OW000014O2KSYA0 | 068OW000014bhkjYAA |
| AFS - Century Liva            | a4EOW000000iKcX2AU | 068OW0000143J3VYAU | 068OW000014bcl8YAA |
| AFS - Century Regalia Phase 1 | a4EOW000000iKe92AE | 068OW000014NaknYAC | 068OW000014bcpxYAA |
| AFS - Century Regalia Phase 2 | a4EOW000000iKhN2AU | 068OW000014OA5DYAW | 068OW000014bLZ6YAM |

Backups (record JSON + previous .docx): `backups/prod-century-real-estate/instantdocs-templates/2026-12-10-basic-rate-before/`. Rollback = set `x360dc__Active_Version_Id__c` and `x360dc__Object_Query__c` back from the record JSON.
Test: generated Kindle AFS for B-7861 (DocGen-00062, file 068OW000014bLlwYAE, attached to the booking) → BASIC 7922.41, all other totals unchanged.
Not changed: AFS - Century Seraya Phase 1/2 (use FI `Total_Basic_Cost_after_Discount_Rs_SqFt__c` = Basic_Sale_Value_After_Discounts ÷ Chargeable Area, a different formula; awaiting customer decision) and Consent Letter - Cost Breakup (not an AFS; same old field).

## 2026-12-15 · Consent Letter - Cost Breakup rate; Seraya decision (prod)

Customer reply to the 2026-12-10 open points:

- **Seraya Phase 1 & 2 AFS:** keep Basic Sale Value After Discounts. The templates already print FI `Total_Basic_Cost_after_Discount_Rs_SqFt__c` (= `Basic_Sale_Value_After_Discounts__c` ÷ Chargeable Area; Chargeable Area = SBA and no car parks on all 287 Seraya bookings). No change made.
- **Consent Letter - Cost Breakup** (a4EOW000000iKSr2AM): "Base Price" rate `{Total_base_Rate_After_Discount__c}` → `{Financial_Info_s__r | calc:'Basic_Sale_Vale_Excluding_Carpark__c / SBA_Sq_Ft__c' | toFixed:2}`; both fields added to the Financial_Info_s__r sub-query. Active version 068OW0000143X4kYAE → 068OW000014sVTxYAM. Backup: `backups/prod-century-real-estate/instantdocs-templates/2026-12-15-consent-cost-breakup-before/`.
  Test: B-7861 (DocGen-00065, file 068OW000014smT4YAI, attached to the booking) → "Base Price 7922.41 Sq.ft, 11685553".

Open: where `Basic_Sale_Vale_Excluding_Carpark__c` is blank, the AFS BASIC and this rate print 0.00. 145 bookings in the updated projects; all Cancelled except Liva **B-6174** (Processed). Not yet raised with the customer.

## 2026-12-15 · Consent Letter - Cost Breakup: no decimals in the amount column (prod)

Added `| toFixed:0` to the 12 amount tags (Basic_Sale_Vale_Excluding_Carpark__c, Total_Car_Park_Charges__c, BESCOM/BWSSB deposits, Clubhouse, Legal, Site Infra, both GST fields, Agreement_Value__c, Maintenance, Corpus), as in the AFS templates. Base Price rate keeps `toFixed:2`; Area unchanged. Query unchanged.
Active version 068OW000014sVTxYAM → 068OW000014tEMCYA2. Backup: `backups/prod-century-real-estate/instantdocs-templates/2026-12-15-consent-decimals-before/`.
Test: B-8366 (DocGen-00069, file 068OW000014tU97YAE) → Base Price 5490.37 Sq.ft, 6506088; GST 340304 + 46200; Total 8116593.
