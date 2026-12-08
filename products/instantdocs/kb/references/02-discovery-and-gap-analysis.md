# 02 · Discovery (read-only) and the gap analysis

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Goal: know every place the old tool is used, every rule behind each document, and what InstantDocs can do as-is,
before writing anything. All commands below are reads. Save every result under `org\`.

## 1. Scan the whole org, not just the button in the client's deck

Go Au Pair's deck showed **one** button; the org had **12** Conga buttons/links, 7 of them on layouts (5 more
templates). Scan first, then scope.

```bash
export MSYS_NO_PATHCONV=1; SF="$APPDATA/npm/sf.cmd"; O=ClientQA; mkdir -p org/scan; cd org/scan
# every custom button/link (Conga URLs contain apxtconga4 / composer)
"$SF" data query -o $O -q "SELECT Id, Name, PageOrSobjectType, Url FROM WebLink" --json > weblinks.json
# Conga templates (+ newest attachment = the template file), queries
"$SF" data query -o $O -q "SELECT Id, Name, APXTConga4__Name__c, APXTConga4__Description__c, (SELECT Id, Name, LastModifiedDate FROM Attachments ORDER BY LastModifiedDate DESC LIMIT 1) FROM APXTConga4__Conga_Template__c" --json > tmpl_full.json
"$SF" data query -o $O -q "SELECT Id, Name, APXTConga4__Name__c, APXTConga4__Description__c, APXTConga4__Query__c FROM APXTConga4__Conga_Merge_Query__c" --json > queries_all.json
# custom code that calls Conga (launcher classes write data before generating - see Hero)
"$SF" data query -o $O --use-tooling-api -q "SELECT Name, Body FROM ApexClass WHERE NamespacePrefix = null" --json > apex.json
"$SF" data query -o $O --use-tooling-api -q "SELECT Name, Markup FROM ApexPage WHERE NamespacePrefix = null" --json > vf.json
"$SF" data query -o $O --use-tooling-api -q "SELECT Name, Body FROM ApexTrigger WHERE NamespacePrefix = null" --json > trg.json
#   then grep them for: APXTConga4 | Conga_Composer | composer.congamerge | the template/query Ids
# layouts and Lightning pages, to see which buttons users can actually click
"$SF" project retrieve start -o $O -m Layout -m FlexiPage --target-metadata-dir md   # unzip, then grep each button name
```

For each button found, record: object, label, on which layouts/pages (none = probably unused, but **do not retire
it** unless the client says so), the templates (`templateid=`), queries (`QueryId=`), reports (`reportid=`).

## 2. Read each document's rules

- **The button URL**, parameter by parameter (dictionary: `04-conga-to-instantdocs.md` §1). Each line is a
  requirement ("the customer says every line matters").
- **Template files**: download the newest Attachment of each Conga template
  (`sf api request rest "/services/data/v62.0/sobjects/Attachment/<id>/Body" --stream-to-file org/templates/<name>.docx`).
  A template can have many older attachments (Go Au Pair CCSA had 13: v15.3…v15.8); Conga uses the newest.
  On Hero the archive copy was **older** than the template behind the sample PDFs: the PDF is the layout truth.
- **Reports** used by Conga (`reportid=`): `GET /services/data/v68.0/analytics/reports/<id>/describe` → filters
  (the first filter gets Conga's `fv0`), columns (labels = Conga tag names), groupings, sort.
- **Queries** (`QueryId=[Alias]<id>?pv0=…`): the SOQL with `{pv0}` placeholders.
- **Launcher Apex / formula fields** behind the button (Hero: `GenerateLoanKitController_UBL` built the URL and
  wrote data first; Go Au Pair: formula `Conga_CCSA_Button_Val__c` gated the button).
- **Saved outputs** of the old tool in the org (Attachments/Files on the record or on e-sign agreements) — free
  reference PDFs; save them under `org\conga_outputs\`.
- **Describes** of every object involved: `sf sobject describe -s <Obj> -o $O --json > org/schema/<Obj>.json`.

## 3. Data checks that changed decisions

| Check | Query idea | Finding that mattered |
|---|---|---|
| Real e-mails in the sandbox | `SELECT COUNT() FROM Contact WHERE Email != null` vs `… LIKE '%.invalid'` | 74k real addresses → never press e-sign/e-mail buttons there |
| E-sign behaviour | agreements + their attachments by date (`echosign_dev1__SIGN_Agreement__c`) | Conga created a **draft**; staff attached a pro-rata PDF days later, then sent |
| Fill rates | `SELECT COUNT() FROM X WHERE Field__c != null` | Hero: `Communication_Address__c` empty on all 498 loans → use another source |
| Field meaning | look at 3-4 real records | Hero: `Name_for_sanction_letter__c` held a *person* on company loans |
| Side effects | triggers/flows on objects the old tool updates | A field stamp on Account fired 3 triggers (field audit) + 2 flows |
| Volume / heap | biggest record (most children/photos) | Go Au Pair: 56 photos on one family → slots + previews |
| Id format | how ids are stored in text fields | Workshop Opportunity field stored 15-char Ids |
| Is InstantDocs in use | templates, Document Manager, Error_Log counts; existing wrapper classes | 0 templates, never authorised → authorise first |

## 4. The gap-analysis document (structure that worked)

Make it a shared doc (Claude Docs) or Word, whichever the user prefers. Sections, in this order
(full example: `case-studies/goaupair-gap-analysis.md`):

1. **Summary** — can InstantDocs replace it, the 3-4 items that decide feasibility and how each is settled
   (e.g. e-sign tags, multi-document PDF, sending, photos), decisions taken, sources reviewed.
2. **Current setup** — table: old-tool parameter → value in the link → what it does.
3. **Gap analysis** — table: # · component as found in the sandbox · can InstantDocs do it as-is? · proposed
   approach · effort (Low/Medium/High/To confirm).
4. **Other buttons in this org** — table per button: object, template, data, build notes, effort.
5. **Risks to prove first** — scratch tests: test · what we check · fallback that keeps behaviour identical.
6. **What else could break** — risk · what we found · how we avoid it (real e-mails, never-used InstantDocs,
   automation on shared records, Apex limits, page breaks, e-sign field sizes, value formats, label sheets,
   layout changes, community users, sandbox refresh).
7. **Questions for the client** — grouped (Scope, Templates, E-sign, Testing and go-live); only what the sandbox
   could not answer.
8. **Next steps**.
9. **Build status** — added later and kept current (what users click, results in QA, open items).

Re-analyse after each user decision (signing tool, "works exactly the same", parallel run, scope) and update the
doc rather than writing a new one. State clearly that nothing was changed in the org so far.

## 5. Gate A — decisions to get from the user

- Which documents are in scope (all buttons found, or a subset)?
- Parallel run with the old tool, or replacement? (Parallel → never touch the old tool.)
- Signing: stays with the current e-sign tool, or 360's?
- Parity level: "exactly the same" (output, clicks, e-sign settings, stamps) vs agreed differences.
- Demo priority (e.g. generation first, e-sign later), and which side effects to skip for the demo (field stamps).
- Approach approval: Apex wrappers for data/images/merge (per the dev spec), new buttons labelled "360".
- Permission to write in the sandbox for scratch tests (Gate B).
