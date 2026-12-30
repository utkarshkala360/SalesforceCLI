# InstantDocs actions log: HR Org - Sandbox 2

## 2026-12-23: Dropbox Sign → InstantDocs template migration

Source: `HelloSign__Template__c` in HR Org - Production (read-only). Scope (user decision): **Active** templates with a
.docx file only. Merge tags were placed by script at the blanks next to the field labels, using each template's
`HelloSign__MergeFields__c` list. Blanks that have no Salesforce field (Effective Date, signer name and title) are left
for the signer. The tag placement list is in `workspace/--sandbox-hr-org-2--/instantdocs/build/tag-placements.md` (git-ignored).

Created in Sandbox 2 (`x360dc__Template__c`, Document Type Pdf, Document Name = template name):

| Template                       | Id                 | Object  | Active version                                | Test generation                                                |
| ------------------------------ | ------------------ | ------- | --------------------------------------------- | -------------------------------------------------------------- |
| Reseller Agreement             | a9qce0000005CyDAAU | Account | 068ce00000AK61tAAD                            | DocGen-00116 Completed                                         |
| Partnership Agreement          | a9qce0000005CzpAAE | Account | 068ce00000AJyZ0AAL                            | DocGen-00117 Completed                                         |
| MSA 360 Degree Cloud LLC APP   | a9qce0000005D1RAAU | Account | 068ce00000AK657AAD                            | DocGen-00118 Completed                                         |
| MSA 360 Degree Cloud Pvt APP   | a9qce0000005D33AAE | Account | 068ce00000AK60OAAT                            | DocGen-00119 Completed                                         |
| 360 Degree Cloud LLC - PS SOW  | a9qce0000005D4fAAE | Deal__c | 068ce00000AK2BCAA1 (v2, + webSettings.xml)    | DocGen-00120 stuck Draft (v1 failed inspection); v2 not tested |
| 360 Degree Cloud Pvt - PS SOW  | a9qce0000005D6HAAU | Deal__c | 068ce00000AK5qeAAD (v2, + footnotes/endnotes) | not tested                                                     |
| Referral Partner Agreement LLC | a9qce0000005D7tAAE | Account | 068ce00000AK6DBAA1                            | not tested (credits exhausted)                                 |
| Reseller Partner Agreement     | a9qce0000005D9VAAU | Account | 068ce00000AK6GPAA1                            | not tested (credits exhausted)                                 |

Test records: Account 001ce00000g0z9pAAA, Deal a2lce000000CNIbAAO. On this Deal, `SmartdocsCounter` may have raised the quote counter.

Not migrated, because prod holds only a PDF for them: 360 Degree Cloud LLC - Client NDA, 360 Degree Cloud Pvt - Client NDA,
360 Degree Cloud LLC - FTR SOW, 360 Degree Cloud Pvt - FTR SOW. Also not migrated: Send Quote For Signature (no file;
Sandbox 2 already has an InstantDocs template with that name).

Open items:

- `Payment_Frequency__c` is in both SOWs' Dropbox Sign field list but has no label in the document. Where should it go?
- Sandbox 2 has hit its InstantDocs credit limit. The SOW, Referral and Reseller Partner templates need a test once credits are added.
