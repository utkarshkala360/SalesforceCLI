# 05 · Build: Apex service, templates, publish, buttons, layouts

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Reference code: `reference-implementation/goaupair/sfdx` (complete, deployed in QA) and
`reference-implementation/hero/apex` (an existing client controller extended by routing on template name).

## 1. Architecture that worked (Go Au Pair)

```
WebLink "360 <Doc> (InstantDocs)"  (button or link, label starts with "360")
  → /lightning/cmp/c__gapIdocsLauncher?c__recordId={!Obj.Id}&c__doc=<DOC>
      LWC: progress steps, polls, "Open PDF", "Back to record", cleans up on failure
  → Apex GAP_InstantDocsService (with sharing)
      pre-check (same rule/message as the old button)
      wrapper data: GAP_CongaReportRows (client's reports) / SOQL / photo slots / e-sign tag texts / dates
      ONE x360dc.DocumentGeneration.dispatch(...) per step
      status(jobIds, expectedKeys) for the page to poll
      removeParts(...) clean-up;  private without sharing class Config (templates, cover file, engine housekeeping)
  → GAP_ThumbJob (Queueable, Database.AllowsCallouts): photo previews in chunks of 10, chains itself
```

Why an LWC page and not a Flow/quick action: multi-step runs with polling, a visible progress list, and a clean
"Open PDF" at the end; one component serves all documents (`c__doc` = CCSA | TRANSITION | SUPPORT | WS_LABELS |
WS_NAMETAGS | WS_LETTERS).

If the org **already has** an InstantDocs controller (Hero: `InstantDocsCustomDocController`, routing by template
Name prefix in `resolveWrapperType` → builder → `listOfWrapper`), extend it in its own style instead of adding a
parallel framework: retrieve, commit the original, add a route + builder, keep every key it already sends.

## 2. Apex service checklist

- Find templates **by Name** (no hard-coded Ids), in a `without sharing` inner class (`Config`), `IsActive = true`.
- Template names: `<Client prefix> 360 - <Document>` (e.g. "GAP 360 - CCSA"); parts and package as separate names.
- Pre-check first; throw `AuraHandledException(<old tool's exact message>)`.
- Wrapper per document: `commonWrapper()` (dates in the old formats, e-sign tag texts), lists via `putList` with
  optional `<Alias>Has` flag, scalars from a single-row report, fixed photo slots.
- `dispatch(recordId, Map<templateName, wrapper>)` builds one map per document and calls dispatch **once**.
- `status(jobIds, expectedKeys)`: query the manager with `LIKE '<15>%'`, map template name → key, resolve
  ContentDocument Ids of finished outputs.
- Clean-up of temporary/part files + part manager rows: do it in **system mode** — the engine's files are owned by
  the InstantDocs-authorised user, so `delete as user` fails for normal users (seen 2 Dec 2026: a staff user's run
  left both part PDFs and their manager rows). Restrict deletes tightly (template names, record, last few minutes).
- Use `WITH USER_MODE` for business data the user should be allowed to see; `WITH SYSTEM_MODE` only for
  configuration and engine housekeeping, documented in a comment.
- Test classes are needed before production (≥75% coverage): mock `x360dc` calls behind a small interface or
  `Test.isRunningTest()` branches (as `readImage` does); cover pre-check, wrappers, status, clean-up.

## 3. Photos and heavy data

- Pass file **Ids**, not image bytes, in wrappers (heap 6 MB).
- Previews: Queueable per 10 photos; `PageReference(orgDomain + '/sfc/servlet.shepherd/version/renditionDownload?rendition=THUMB720BY480&versionId=' + id).getContent()`;
  keep only JPEG/PNG (magic bytes `ffd8ff` / `89504e47`); fallback to originals ≤ 2.5 MB; reads before DML.
- Slots: decide the max from the data (Go Au Pair: largest family had 56 family + 34 other photos → 60 + 40 slots).

## 4. Templates

**Preferred mode: the 360 InstantDocs Word add-in** (Create → Preview → Live), and it's what we recommend to clients.
The scripted route below (convert or build the .docx, publish from the CLI) is allowed when the add-in can't do the
job: Conga conversions, repeatable scripted edits, a machine where the add-in doesn't work. See `03` §11. Either way,
write tags in exact API-name case, and judge output only from real generations (`03` §10).

Scripted route:

1. Convert (pipeline in `04` §4) or build by script; never hand-edit XML without an asserting script
   (Hero's `build_<doc>_vN.py` pattern: labelled edits K1, K2…, each asserts its anchor count, final global checks:
   loops balanced, earlier fixes still present).
2. Create the template record (inactive), publish the file, activate, verify:
   ```
   set IDOCS_ORG=ClientQA
   py scripts\idocs.py create-template "ACME 360 - Invoice" Opportunity PDF "Invoice"
   py scripts\idocs.py publish <templateId> build\templates\Invoice_v1.docx [build\templates\Invoice.soql]
   ```
3. Upload static assets (cover PDF) to the package template with a fixed Title; look them up by Title in system mode.
4. Keep `build\templates_live\` = the active file of every template + `templates.json` (Id, Name, object, type,
   document name, active version) — this is what rebuilds the org after a sandbox refresh.

## 5. Buttons, links, layouts

- WebLink (metadata), URL type, opening the LWC:
  ```xml
  <WebLink xmlns="http://soap.sforce.com/2006/04/metadata">
      <fullName>CCSA_360_InstantDocs</fullName>
      <availability>online</availability>
      <displayType>button</displayType>          <!-- link for a "Custom Links" section -->
      <linkType>url</linkType>
      <masterLabel>360 CCSA (InstantDocs)</masterLabel>
      <openType>sidebar</openType>               <!-- links used replace -->
      <url>/lightning/cmp/c__gapIdocsLauncher?c__recordId={!HFApp__c.Id}&amp;c__doc=CCSA</url>
  </WebLink>
  ```
- Put it **next to** the old tool's item: same layouts; a Conga *custom link* in a "Custom Links" section → add a
  link there; a Conga *button* → add a button (Lightning shows it in the actions menu ▾).
- Layout change = one added line. Retrieve the layout, save the original to `log/layout_backup/`, add the line,
  diff (exactly one line), deploy that layout only. Deploy WebLinks before layouts.
- Lightning record pages with dynamic actions (Hero) need the action added to the FlexiPage too. A FlexiPage can
  fail to deploy for unrelated reasons (Hero: a broken filter "ABB STP" on one page) → deploy the others, report it.
- Keep buttons off community/portal layouts unless the old ones are there.
- New buttons may need a hard refresh (Ctrl+Shift+R) before users see the new label.

## 6. Deploy discipline

**In this repo** (never `-m` or `--manifest`; tests with every Apex deploy):

```bash
C=customers/sandbox-acme/main/default; O="Acme - Sandbox"
./scripts/retrieve.ps1 customers/sandbox-acme      # or: sf project retrieve start --source-dir $C/classes/<Class>.cls -o "$O"
# new components: ./scripts/retrieve-new.ps1 sandbox-acme "ApexClass:<Class>"
# edit, then check drift right before deploying:
sf project retrieve start -o "$O" -m ApexClass:<Class> --output-dir workspace/sandbox-acme/instantdocs/org/drift   # scratch copy only
diff workspace/sandbox-acme/instantdocs/org/drift/classes/<Class>.cls <(git show HEAD:$C/classes/<Class>.cls)
sf project deploy start -o "$O" --source-dir $C/classes/<Class>.cls --source-dir $C/classes/<Class>Test.cls \
   --source-dir $C/lwc/<lwc> --test-level RunSpecifiedTests --tests <Class>Test --dry-run
sf project deploy start -o "$O" --source-dir ... (same) --test-level RunSpecifiedTests --tests <Class>Test
```

Original (standalone `build\` repo, Windows):

```bash
cd build/sfdx
sf project retrieve start -o ClientQA -m ApexClass:<Class>          # before changing a class someone else may edit
git add -A && git commit -m "Retrieve <Class> as-is before <change>"
# edit, then:
sf project deploy start -o ClientQA -m ApexClass:<Class> -m LightningComponentBundle:<lwc> --wait 10 --dry-run   # sandbox
sf project deploy start -o ClientQA -m ApexClass:<Class> -m LightningComponentBundle:<lwc> --wait 10
git commit -am "<what and why>"
```

- `deploy validate` rejects `--test-level NoTestRun`; use `--dry-run` for a check in sandboxes [Hero]. (In this repo,
  run the specified tests anyway.)
- Note `LastModifiedDate` of shared classes and re-check it right before deploying [Hero].
- Log every org change in `log/actions.log` (what, ids, when) — it drives clean-up and the client change list.

## 7. Prove before building (scratch tests, Gate B)

A scratch template on the same base object ("ZZ SCRATCH … - delete"), one feature per test:
wrapper scalars/lists (with and without a base field), `listOfWrapper` vs `listOfObjectFields`, raw e-sign tags,
`{#Pages}` image (top-level / in a loop / in a table), `{:appendPdf}` position, cover as image, two documents in one
dispatch, two dispatches in one transaction. Record each result (DocGen number) in the gap doc. Delete the scratch
template and its outputs when done (with approval).

## 8. Standard (no-code) generation: buttons, wizard, bulk, Flow [Official docs]

Use the package's own buttons and wizard when a document needs **no Apex data** (no X360ID values, images from
files, or merged PDFs). Use the custom launcher + `dispatch` (§1) when it does. Source:
`../official-docs/feature-user-guide.md` §5–7, §11–12, and `installation-setup-guide.md` §4.

**Org prerequisites** (each one shows up as "no templates in the dropdown" when missing):
- License authorised (App Config → License Manager → "Authorize & Sync with Server").
- `X360_InstantDocs_User` (or `_Admin`) assigned. Users log out and back in afterwards.
- **Sharing Rule on `x360dc__Template__c`** (criteria `IsActive__c = TRUE`, Read Only, to a public group of InstantDocs
  users). The User permission set has no View All.
- The object enabled under InstantDocs Setup → **Step 1: Salesforce Object Support**.
- Remote Site Setting `x360InstantDocs` active (callout errors otherwise).

**Buttons** (InstantDocs Setup → **Step 2: Manage Buttons** → New Button → Deploy):

| Type | How users run it | Then add it to |
|---|---|---|
| URL Button (Detail Page) | `…?c__recordId={!Obj.Id}&c__mode=auto|view[&c__templateId=<id>]`. `auto` generates at once with the given template; `view` opens the wizard | Page layout → Custom Buttons |
| Quick Action (Detail Page) | "Create Document" opens the wizard | Page layout → Salesforce Mobile and Lightning Experience Actions |
| List View Button (Bulk) | Select rows → bulk generation. Up to 49 records start at once; with more, users choose "selected only" or "all list view records" | List View Button Layout |

In this repo, a button the package deploys is still a layout change: retrieve the layout first, add one line, and keep
"360" in the label when running in parallel with an old tool.

**Wizard**: Select Template (active templates for this object) → Document Type (Doc/Pdf) → optional
**"Send email with generated document"** → generate. Then it returns to the record; the file is in Files. **Never turn on
the e-mail toggle in a sandbox with real addresses** (hard rule).

**Field access check**: after a template is chosen, fields the user can't read are listed. "Continue Anyway" prints
them **blank**.

**Bulk Document Generation tab**: source = Report or List View → select records → template + type → generate.
- Report source: **tabular**, first column `Id`, and an auto-number field `Filter_Number` (format `{000000}`, filter
  `> 0`, sorted ascending). This is a **new field**, so it needs the client's approval (`critical-instructions/objects-and-fields.md`).
- Over 100 records runs as a background batch with an e-mail when done. Report source or "Select All" shows no progress
  table, only the e-mail.
- Existing custom bulk work in this repo: `customers/sandbox-century-real-estate` (`InstantDocsBulkGenerationController`).

**Flow**: the invocable action "Create X360 Document Manager" (`03` §1). Search "Document Manager" in Flow Builder; the
two official guides name it differently. One input per record; generation is async; `isSuccess` only means it started.
Any record-triggered flow that generates documents must have ISCHANGED entry conditions (`critical-instructions/flows.md`).

**History on the record**: Lightning App Builder → "360 InstantDocs Custom Related List Component" with
`pNoteObjectApiName = x360dc__X360_Document_Manager__c`, `pLookupField = x360dc__Parent_Record_Id__c`. The official
example uses the wrong namespace `x360InstantDocs__`.
