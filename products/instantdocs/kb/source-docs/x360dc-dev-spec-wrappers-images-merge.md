# 360 SmartDocs (x360dc / "InstantDocs") — Data-Set Wrappers, Images & Multi-Document Merge
### Implementation spec — hand this to the other team's Claude. Everything needed to generate ONE merged PDF from 3 documents built on 3 different base objects.

This describes the exact, working pattern used in a production Salesforce org (real-estate, `x360dc` managed package = "360 SmartDocs"). It is self-contained: an engineer or an AI agent can implement the whole flow from this document. Nothing here depends on the managed package's internals — you only build Apex that feeds data to one global method and author Word templates with specific merge tags.

---

## 0. Mental model (read first)

- A **Template** (`x360dc__Template__c`) is a Word/.docx with merge tags. Each template is bound to **one base SObject** (`x360dc__SObject_Name__c`, e.g. `Account`, `Order__c`). It generates **one document per record** of that object.
- Merge tags come in two families:
  1. **Record fields** — normal Salesforce field paths relative to the base object: `{Field__c}`, `{Parent__r.Name}`, child loops `{#ChildRel__r}…{/ChildRel__r}`.
  2. **Custom data-sets** — anything that is NOT a plain field path on the base object. These are the "wrappers". They are keyed `X360ID.<key>` and you SUPPLY them at generation time from Apex. Used for: tables assembled in code, images, and PDFs to merge in.
- Generation is triggered by ONE global call: **`x360dc.DocumentGeneration.dispatch(List<Map<String,Object>> fieldValuesMapCustom)`** — one `Map` per document to produce. It runs async (batch) and returns a `jobId`.
- **Merging** multiple PDFs into one output is done with the template directive **`{:appendPdf X360ID.<key>}`**, where `<key>` resolves to a **ContentDocument Id of a PDF**. The appended PDF is spliced into the generated document at that position. This is the ONLY merge primitive you need.

---

## 1. The generation call — exact shape

```apex
List<Map<String,Object>> fieldValuesMapCustom = new List<Map<String,Object>>();

Map<String,Object> fm = new Map<String,Object>{
    'x360dc__Template__c'           => String.valueOf(templateId),   // the x360dc__Template__c Id
    'x360dc__Parent_Record_Id__c'   => String.valueOf(recordId),     // the base record this doc is for
    'x360dc__Parent_Object_Name__c' => objectApiName,                // e.g. 'Booking__c' — must equal the template's base object
    'x360dc__Created_From__c'       => 'Flow/Apex',
    'x360dc__Status__c'             => 'Draft',
    'x360dc__Document_Type__c'      => 'PDF'                          // 'PDF' | 'Word' ; use 'PDF' for merging
};

// --- custom data-sets go in these two keys (both JSON strings) ---
fm.put('listOfObjectFields', JSON.serialize(singleValueMap));  // Map<String,String> — SCALAR data-sets
fm.put('listOfWrapper',      JSON.serialize(tableWrapperMap)); // Map<String,Object> — TABLE/LIST data-sets

fieldValuesMapCustom.add(fm);

String jobId = x360dc.DocumentGeneration.dispatch(fieldValuesMapCustom);
```

`dispatch` accepts many maps at once; each produces its own document. **`listOfObjectFields` and `listOfWrapper` are the two magic keys** the package reads for custom data-sets. Omit either if unused.

---

## 2. Data-set wrappers — the two kinds

### 2a. Scalar data-set → `listOfObjectFields`
A `Map<String,String>` of `X360ID.<key>` → a single value (a string, number, or — most often — a **ContentDocument Id** for an image/PDF).

```apex
Map<String,String> fieldMap = new Map<String,String>();
fieldMap.put('X360ID.floorPlanImage', floorPlanContentDocumentId); // an image file's ContentDocument Id
fieldMap.put('X360ID.annexureDoc',    annexureContentDocumentId);  // a PDF file's ContentDocument Id
fieldMap.put('X360ID.someComputedText','Rupees One Lakh Only');    // a plain string also works
fm.put('listOfObjectFields', JSON.serialize(fieldMap));
```

Template usage of a scalar key:
| Purpose | Tag in the Word template | Value you pass |
|---|---|---|
| Plain text/number | `{X360ID.someComputedText}` | any string |
| **Embed an image** | `{#Pages(X360ID.floorPlanImage)}{%page}{/}` | ContentDocument Id of an image (PNG/JPG), or a multi-page PDF — each page renders |
| **Append/merge a PDF** | `{:appendPdf X360ID.annexureDoc}` | ContentDocument Id of a PDF |

### 2b. Table/list data-set → `listOfWrapper`
A `Map<String,Object>` of `X360ID.<key>` → a `List<Map<String,String>>`. Each inner map is ONE table row; its keys are the column tags.

```apex
List<Map<String,String>> rows = new List<Map<String,String>>();
for (Payment_Milestones__c pm : milestones) {
    rows.add(new Map<String,String>{
        'milestoneName'    => pm.Milestone_Name__c,
        'chargePercentage' => String.valueOf(pm.Charge2Percentage__c),
        'amountIncGst'     => String.valueOf(pm.Total_of_all_Charges_Amount_Inc_GST__c)
    });
}
Map<String,Object> wrapperMap = new Map<String,Object>();
wrapperMap.put('X360ID.paymentSchedule', rows);
fm.put('listOfWrapper', JSON.serialize(wrapperMap));
```

Template usage (loop wraps the WHOLE repeating table row — open at the start of the first cell, close at the end of the last cell):
```
{#X360ID.paymentSchedule}   {milestoneName}   {chargePercentage}   {amountIncGst}   {/X360ID.paymentSchedule}
```
- Keys are **case-sensitive** and must match the Apex map keys EXACTLY (`milestoneName`, not `MilestoneName` or the field API name).
- An empty list renders the header with no data rows (fine).
- All values are strings — format numbers/dates in Apex before putting them in the map.

---

## 3. Template tag reference (quick card)

| You want | Tag |
|---|---|
| Base-object field | `{Field__c}` |
| Parent field | `{Lookup__r.Name}` |
| Child table (real relationship) | `{#ChildRel__r}{Field__c}{/ChildRel__r}` |
| Filtered child | `{#ChildRel__r}{#Type__c == "X"}…{/}{/ChildRel__r}` |
| Custom scalar | `{X360ID.key}` |
| **Image** (from ContentDocument Id) | `{#Pages(X360ID.key)}{%page}{/}` |
| **Merge/append a PDF** | `{:appendPdf X360ID.key}` |
| Custom table | `{#X360ID.key}{col1}{col2}{/X360ID.key}` |

Rules of thumb: anything the base object can reach by a field path → use a normal field tag; anything assembled in code, or an image/PDF file → use an `X360ID.*` data-set.

---

## 4. ⭐ Merging 3 documents on 3 DIFFERENT base objects into ONE PDF

x360dc generates one doc per (template + base record). There is no "one dispatch, three base objects" call. You merge with `{:appendPdf}`: generate the pieces as PDFs, then a **master template** appends them. Full recipe:

### Design
- Pick (or create) a **master template** on one of the three base objects — call it **A** (e.g. the "cover"/primary object). Templates **B** and **C** are built on the other two base objects.
- The master A template's body ends with the append directives, e.g.:
  ```
  …A's own content…
  {:appendPdf X360ID.docB}
  {:appendPdf X360ID.docC}
  ```
  (Add a page break before each if you want each sub-doc to start on a new page.)

### Orchestration (one Apex entry point = "one go" for the user)
```apex
// INPUT: the three base record ids + the three template ids. (Resolve related ids as your model dictates.)
// STEP 1 — generate B and C as PDFs.
String jobB = x360dc.DocumentGeneration.dispatch(new List<Map<String,Object>>{ buildMap(tmplB_Id, recB_Id, 'ObjB__c', null, null) });
String jobC = x360dc.DocumentGeneration.dispatch(new List<Map<String,Object>>{ buildMap(tmplC_Id, recC_Id, 'ObjC__c', null, null) });

// STEP 2 — when B and C finish, read each output file's ContentDocument Id (see §5).
//          dispatch is async (batch); orchestrate with a Queueable/poll on x360dc__X360_Document_Manager__c
//          (see §5) so you proceed only after both are 'Completed'.
Id docB_ContentDocumentId = outputContentDocumentId(jobB);
Id docC_ContentDocumentId = outputContentDocumentId(jobC);

// STEP 3 — generate the MASTER A, passing B's and C's PDFs as scalar data-sets so {:appendPdf} can splice them in.
Map<String,String> appendMap = new Map<String,String>{
    'X360ID.docB' => String.valueOf(docB_ContentDocumentId),
    'X360ID.docC' => String.valueOf(docC_ContentDocumentId)
};
String jobA = x360dc.DocumentGeneration.dispatch(
    new List<Map<String,Object>>{ buildMap(tmplA_Id, recA_Id, 'ObjA__c', JSON.serialize(appendMap), null) }
);
// STEP 4 — A's output PDF now contains A + B + C merged. That ContentVersion/ContentDocument is your single deliverable.
```
`buildMap(templateId, recordId, objectName, listOfObjectFieldsJson, listOfWrapperJson)` is a tiny helper that returns the §1 map (put the JSON strings in `listOfObjectFields` / `listOfWrapper` when non-null).

**Why this is the right approach:** `{:appendPdf}` is the package's only merge primitive and it already powers the annexure merge in production. A master-with-appends gives one final PDF, controls order and page breaks, and keeps each sub-document's own base object/tags intact.

**Alternative (if you'd rather not author a master template):** generate A, B, C independently, collect the three ContentVersions, and merge them with any PDF-merge utility available to you (an Apex PDF library, a callout to a merge service, or a tiny LWC using pdf-lib). The x360dc-native route above avoids that extra dependency.

---

## 5. Getting a generated document's output PDF (needed for the append chain)

Each dispatched document is tracked by **`x360dc__X360_Document_Manager__c`**:
- `x360dc__Batch_Job_Id__c` = the `jobId` returned by `dispatch` (filter by this to get the docs of one run).
- `x360dc__Status__c` = `Completed` / `Failed` / in-progress.
- `x360dc__Document_Version_Id__c` = the **ContentVersion Id** of the finished file.

To get the **ContentDocument Id** (what `{:appendPdf}` needs) from that ContentVersion:
```apex
Id contentDocumentId = [SELECT ContentDocumentId FROM ContentVersion
                        WHERE Id = :documentVersionId WITH USER_MODE].ContentDocumentId;
```
Poll/await `x360dc__Status__c = 'Completed'` before STEP 3 (dispatch is batch/async — use a Queueable chain or a scheduled re-check; do not read the version id until the manager row is Completed).

---

## 6. Real production example (the pattern these rules came from)

A "Booking" document (base object `Booking__c`) that embeds a floor-plan image and appends an annexure PDF, with a code-built payment-schedule table:

- **Floor-plan image**: scalar `X360ID.bookingImage` = latest ContentDocument on the Booking's Unit titled "floor plan". Template: `{#Pages(X360ID.bookingImage)}{%page}{/}`.
- **Annexure PDF (merge)**: scalar `X360ID.annexureDoc` = a ContentDocument on the Tower titled "annexure". Template: `{:appendPdf X360ID.annexureDoc}` at the end.
- **Payment schedule (table)**: list `X360ID.paymentSchedule` = milestones queried via `Booking.Quotation__c`, ordered by milestone name. Rows `{milestoneName, chargePercentage, amountIncGst}`. Template: `{#X360ID.paymentSchedule}…{/X360ID.paymentSchedule}`.

The exact Apex that builds these (verbatim shape):
```apex
Map<String,String> fieldMap = new Map<String,String>();
if (annexureContentDocumentId != null) fieldMap.put('X360ID.annexureDoc', annexureContentDocumentId);
if (floorPlanContentDocumentId != null) fieldMap.put('X360ID.bookingImage', floorPlanContentDocumentId);
fm.put('listOfObjectFields', JSON.serialize(fieldMap));

Map<String,Object> wrapperMap = new Map<String,Object>();
List<Map<String,String>> pmRows = new List<Map<String,String>>();
for (Payment_Milestones__c pm : milestones) {
    pmRows.add(new Map<String,String>{
        'milestoneName'    => pm.Milestone_Name__c,
        'chargePercentage' => String.valueOf(pm.Charge2Percentage__c),
        'amountIncGst'     => String.valueOf(pm.Total_of_all_Charges_Amount_Inc_GST__c)
    });
}
wrapperMap.put('X360ID.paymentSchedule', pmRows);
fm.put('listOfWrapper', JSON.serialize(wrapperMap));

String jobId = x360dc.DocumentGeneration.dispatch(fieldValuesMapCustom);
```

---

## 7. Gotchas / checklist (don't lose a day to these)

1. **`X360ID.` keys are case-sensitive** and must match between the Apex map key and the template tag, e.g. map key `X360ID.paymentSchedule` ⇄ tag `{#X360ID.paymentSchedule}`; inner row keys `milestoneName` ⇄ tag `{milestoneName}`.
2. **Table loop must wrap the whole table row** — put `{#X360ID.key}` at the start of the first cell and `{/X360ID.key}` at the end of the last cell of the ONE repeating row (not just one cell). Conga/older templates sometimes place the loop-end mid-row; move it past the last column.
3. **Everything in a wrapper is a String** — format currency/%/dates in Apex (`String.valueOf(...)`), the template just prints them.
4. **`{:appendPdf}` needs a ContentDocument Id of a PDF** (not a ContentVersion Id, not a URL). For a generated sub-doc, convert its `Document_Version_Id__c` (ContentVersion) → `ContentDocumentId` first (§5).
5. **`{#Pages(...)}` is for images / page-rendered files**; `{:appendPdf}` is for merging a whole PDF. Don't swap them.
6. **`Document_Type__c` = 'PDF'** on every template in a merge chain (you can't append into a Word output).
7. **dispatch is async** — don't read output ids until `x360dc__X360_Document_Manager__c.x360dc__Status__c = 'Completed'`. Chain with Queueable for the 3-doc merge.
8. **Template base object must equal `x360dc__Parent_Object_Name__c`** in the map, and the record id must be of that object.
9. A plain field path (`{Account.Name}`) that the base object can reach does NOT need a wrapper — only use `X360ID.*` for code-built data, images, or PDFs to merge.

---

### TL;DR for the other team's Claude
Build an Apex method that, per document, assembles a `Map<String,Object>` with the standard `x360dc__*` keys plus `listOfObjectFields` (scalar `X360ID.*`, incl. ContentDocument Ids for images/PDFs) and `listOfWrapper` (table `X360ID.*` as `List<Map<String,String>>`), then call `x360dc.DocumentGeneration.dispatch(...)`. Put `{X360ID.key}` / `{#Pages(X360ID.key)}{%page}{/}` / `{:appendPdf X360ID.key}` / `{#X360ID.key}…{/X360ID.key}` in the Word template. To merge 3 base-object docs: generate the two sub-docs → get their output PDFs' ContentDocument Ids → generate a master template (3rd base object) that ends with `{:appendPdf X360ID.docB}{:appendPdf X360ID.docC}`, passing those ids in `listOfObjectFields`. Output = one merged PDF.
