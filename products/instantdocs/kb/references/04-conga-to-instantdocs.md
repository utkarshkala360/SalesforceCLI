# 04 · Conga → InstantDocs: parameters, tags, data, conversion

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

## 1. Conga button URL parameters (as met in client orgs)

Conga's documentation site blocks automated reads; meanings marked *to confirm* were not verified — confirm with
the client or by watching the button once in a sandbox **without** e-sign/e-mail side effects.

| Parameter | Meaning | InstantDocs equivalent |
|---|---|---|
| `Id` | Master record | Template base object = launcher `recordId` |
| `TemplateId=a,b,c` | Templates, merged in this order into one output | One template per part + package template (`{:appendPdf}`), see `03` §6 |
| `QueryId=[Alias]<id>?pv0=<value>` | Conga query (SOQL with `{pv0}`), rows under `TableStart:Alias` | Apex SOQL with the same filters → `X360ID.Alias` list |
| `ReportId=[Alias]<id>?fv0=<value>` | Salesforce report, first filter = `fv0` | Run **the client's own report** via the Reports API (`GAP_CongaReportRows`) so filters/sorting stay theirs |
| `DC` / `DCL` | Run condition / its error message (Go Au Pair: blocked unless `Conga_CCSA_Button_Val__c = 4`) | Same check in Apex, same message text |
| `MFTSId0` / `MFTS0` / `MFTSValue0` / `UF0` | Field update after the run (Account `Dt_Time_…__c = NOW`); `UF0=0` = switched off | One DML in the Apex service — check triggers/flows/field audit first |
| `OFN` | Output file name | `x360dc__Document_Name__c` |
| `FP0=1` | Output as PDF | `x360dc__Document_Type__c = PDF` |
| `DefaultPDF`, `AWD`, `DS7=3/4`, `SC0`/`SC1` (=Chatter) | Delivery/behaviour switches (*to confirm*; SC = post to Chatter, which is why Conga outputs showed in the record feed) | Decide per client; Chatter post is not built in |
| `ESVisible=1` | Makes Adobe eSign the Conga action (not "review before send") | Adobe Sign phase (`07`) |
| `QVar0`/`QVar1` → `ESRecipient1/2` | Recipients from queries (e.g. OpportunityContactRole Role='Au Pair' / IsPrimary) | Agreement recipients in Apex |
| `ESAgreementName`, `ESMessage`, `ESDataMappingId`, `ESOpportunityId`/`ESAccountId`, `ESCustomField`/`ESCustomFieldValue`, `ESRemindRecipient`, `ESSignatureType` | Adobe Sign agreement settings | Same fields on `echosign_dev1__SIGN_Agreement__c` |
| Ids passed as `{!Obj.Id}` in a Classic link | **15-character** Id | Filter text fields with `id15(recordId)` |

## 2. Conga template syntax → InstantDocs

| Conga | InstantDocs | Notes |
|---|---|---|
| `{{HFAPP_FIELD_NAME}}` (master object prefix + field) | `{Field_Name__c}` | Resolve against the describe; `_NAME` on a lookup → `{Lookup__r.Name}` |
| `{{ACCOUNT_FIELD}}` (parent object prefix) | `{Account__r.Field__c}` | converter `--parent ACCOUNT_=Account__r:Account.json` |
| Date fields | `{X360ID.d_<field>}` formatted in Apex | Conga printed master dates as `M/d/yyyy 12:00:00 AM` |
| `{{TODAY}}` | `{X360ID.todayLong}` | Conga format `MMMM d, yyyy` |
| `{{TableStart:Alias}} … {{TableEnd:Alias}}` | `{#X360ID.Alias} … {/X360ID.Alias}` | Loop must wrap the **whole row**; column tags = sanitised column labels |
| Single-row alias (e.g. AccountInfo) | `{X360ID.Alias_<col>}` scalars | converter `--scalar Alias` |
| `{{TableHide:Alias}}` | table wrapped in `{#X360ID.AliasHas}…{/}` | Apex sets `AliasHas = !rows.isEmpty()` |
| `{{CHECKBOX:Field}}` | `{field_box}` | Apex puts ☒ / ☐ |
| `{{TABLEGROUP:Alias:Field}}` (group headings) | heading row shown when the value changes (`afNHead`) | |
| `IMAGE:` / `Conga_File_URL__c` images | `{#Pages(X360ID.slotImg, 200)}{%page}{/}` per slot | see `03` §5 |
| Adobe text tags `{{…_es_:signerN:…}}` | `{X360ID.es_<key>}` (text from Apex) | inspection rejects them raw |
| Word `MERGEFIELD` (mail-merge style, Hero) | Conga text tag first, then as above | `\* Upper` → `<w:caps/>`; `\# "#,##0.00"` → format in Apex |
| `IF «RowCount»="0"` section hiders (Hero) | **Don't port blindly**: Conga printed the **blank** form at 0 rows on Hero | Reproduce what the sample shows |
| Word `DATE \@ "…"` / `FILENAME` | `{X360ID.today|nowStamp|todayLong|monthYear}` / fixed text | InstantDocs does not refresh Word fields |
| Split tags (one tag over several runs) | joined into one run | `merge_runs.py` + converter `join_split_tags` |

Date keys used by the Go Au Pair converter/Apex: `DATE \@ "M/d/yy"` → `today`; `DATE \@ "M/d/yyyy h:mm am/pm"` →
`nowStamp`; `MMMM d, yyyy` → `todayLong`; `MMM-yy` → `monthYear`.

## 3. Data: reports and queries

- **Reports (Go Au Pair pattern).** `GAP_CongaReportRows.rows(reportDeveloperName, fv0)` runs the report with the
  first filter set to `fv0` (`Reports.ReportManager.runReport(id, metadata, true)`), returns rows as
  `Map<String,String>` keyed by the **sanitised column label** (lower case, non-alphanumerics → `_`) plus a short key
  after `": "` ("Parent Account: Shipping City" → also `shipping_city`). Handles tabular and summary reports (bucket
  order kept). Text values come back with `<br>` for line breaks → converted to `\n`. Report labels are what Conga
  used as tag names, so the converted template tags match automatically.
- **Queries (Hero pattern).** Port the SOQL into the Apex builder with the same filters (`RecordType`, `IsActive`,
  primary applicant, `Type__c`), numbering (`SNo`), fixed slots (`coBorrower0..4`), NA rules. Keep values strings.
- **Launcher side effects.** Hero's Conga launcher wrote data before generating (latest photo URL, pin codes,
  addresses onto Account; linked addresses to co-applicants). InstantDocs doesn't run that step → compute those
  values from the source records in Apex.
- **Format parity.** Copy report formatting: dates like `11/17/26`, multi-select `Asian;White`, currency/number
  formats, Indian grouping, `₹ 5,00,000`, `21 % p.a.` spacing, caps.

## 4. Conversion pipeline (per template)

```
org\templates\X.docx
  → merge_runs.py (docx skill)                      X.merged.docx       tags whole in one run
  → [hfp_slots.py-like step for photo galleries]    slots instead of image loops
  → scripts\conga2idocs.py X.merged.docx X_a.docx org\schema\<Base>.json --prefix <MASTER>_ [--parent ACCOUNT_=Account__r:org\schema\Account.json]
        [--scalar AccountInfo] [--blank Column1] [--lookups lookups.json] [--fixed-filename "…"] [--anchor Name] [--cover] [--append KEY]
        → X_a.docx + X_a.docx.map.json (base fields, loops+columns, scalars, dates, hides) + X_a.docx.adobe.json (e-sign tags)
  → scripts\polish.py X_a.docx X_v1.docx            curly quotes → w:sym; hide-only paragraphs 1 pt
  → scripts\validate_tags.py X_v1.docx <Base> org\schema   (exact-case check)  /  make_query.py (Object Query)
  → py scripts\idocs.py publish <templateId> X_v1.docx [query.soql]      (with approval)
```

Read the converter's report every time: **UNKNOWN** tags must be resolved (add `--parent`, a `--lookups` entry, or
an Apex value) and "parts still containing {{" must be empty. Feed `map.json` (loops/columns) to the Apex wrapper
so every column the template uses is produced.

Hand-built small templates (package/cover, labels) are fine: `scripts/make_package.py` shows a minimal valid docx
(rels + `sectPr` with `pgSz`), cover image + `{:appendPdf}` + hidden `{Name}`.

## 5. Things Conga did that are easy to miss

- Posted outputs to the record's **Chatter feed** (that's why users "see" Conga files on records without a Files list).
- Used Salesforce's **720×480 preview** of photos, not the originals.
- Kept **curly quotes**; printed **blank tables/forms** for empty lists (Hero) or hid them via TableHide (Go Au Pair).
- Printed the template **version** in the footer via an e-sign default field.
- Took ids as **15 characters** in Classic links.
- Ran **pre-generation Apex** that changed data (Hero).
- Left the e-sign agreement as a **draft** so staff could add attachments before sending (Go Au Pair evidence).
