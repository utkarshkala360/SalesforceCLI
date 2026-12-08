---
name: instantdocs-onboarding
description: End-to-end playbook for onboarding a client onto 360 InstantDocs (Salesforce managed package x360dc), usually replacing Conga Composer buttons and templates, with Apex data sets, images, multi-document PDFs and launch buttons, often running in parallel with the old tool. Use whenever someone asks to onboard or migrate a client to InstantDocs, convert Conga (or other) templates or buttons, do a gap analysis or client question list for document generation, build or debug InstantDocs templates, wrappers (X360ID), {#Pages}/{:appendPdf}, publish or activate templates, demo, clean up, hand over, answer client feedback, or prepare production.
---

# 360 InstantDocs client onboarding (this repo)

The knowledge base lives in `products/instantdocs/kb/`. All paths below are relative to it unless they start with
`customers/`, `backups/`, `workspace/` or `products/`.

**Read `products/instantdocs/README.md` first.** Its "Rules in this repo" table overrides the KB wherever the KB
says otherwise: deploy with `--source-dir` (never `-m`/`--manifest`), test classes with every Apex deploy, the
`customers/` / `backups/` / `workspace/` layout, macOS commands, and org aliases of the form `"<Client> - Sandbox"`.
The global rules in `critical-instructions/` and the customer's `customers/<customer>/CLAUDE.md` apply as usual.

## 0. Start

The user normally types one line, for example:

```
/instantdocs-onboarding client="Acme Corp" org="Acme - Sandbox" files="~/Downloads/Acme Onboarding"
```

1. Read the arguments. If the org alias or the input folder is missing, ask once (one AskUserQuestion with all
   missing items), then continue without further questions until Gate A.
2. Find the customer folder for the alias in `customers/customers.json` (e.g. `sandbox-acme`). If the org isn't
   connected, ask the user to log in with `! sf org login web -a "Acme - Sandbox" -r https://test.salesforce.com`;
   Org Guard then creates and maps the folder.
3. Set up the working folders: `workspace/<customer>/instantdocs/{src,org,build,log}` (git-ignored; copy the client
   files into `src/`), `customers/<customer>/docs/instantdocs/`, `backups/<customer>/instantdocs-templates/`.
   Create `customers/<customer>/CLAUDE.md` from `critical-instructions/templates/customer-CLAUDE.md` if it doesn't
   exist, with an "InstantDocs" section (old tool, parallel or replace, decisions).
4. Run phases 1-3 **read-only** and **without stopping**: environment check, discovery, gap analysis + questions.
   Then stop at Gate A with the gap analysis and the decisions you need.
5. Every later phase starts only after the user's go-ahead for that phase (see the gates).

## 1. Hard rules (from real incidents)

| Rule                                                                                                                                                                                                                                                                   | Why                                                                                                    |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| **The org is read-only until the user approves writes**, per action or per clearly named batch. Approval doesn't carry over.                                                                                                                                           | Client sandboxes; other people work there.                                                             |
| **Never remove, retire or change the old tool** in a parallel run. Add new buttons beside the old ones.                                                                                                                                                                | Go Au Pair: "We have to demonstrate InstantDocs running parallel".                                     |
| **Label every new button/link with "360"**.                                                                                                                                                                                                                            | Users must tell old and new apart.                                                                     |
| **Real people in sandboxes.** Compare `SELECT COUNT() FROM Contact WHERE Email != null` with `... LIKE '%.invalid'`. Never trigger e-mail, e-sign sends, the old tool's send buttons or the InstantDocs wizard's "Send email" toggle in a sandbox with real addresses. | Go Au Pair QA had 74k real e-mails.                                                                    |
| **Never publish/activate/overwrite a live template, deploy Apex or delete anything without approval.** Back up first (template record JSON in `backups/<customer>/instantdocs-templates/`).                                                                            | Hero: an add-in Preview overwrote a fixed copy twice.                                                  |
| **Deploy only with `--source-dir customers/<customer>/...` or `scripts/deploy.ps1`.** Retrieve and diff shared classes right before deploying.                                                                                                                         | Same-named classes in other customer folders; a colleague edited the same controller mid-work on Hero. |
| **Every CLI write shows as the authenticated user.** If that's a colleague's login, tell them.                                                                                                                                                                         | Hero CLI was logged in as a colleague.                                                                 |
| **No new Salesforce fields/objects** without permission. Compute values in Apex instead.                                                                                                                                                                               | Client change control.                                                                                 |
| **Customer personal data stays in `workspace/`** and out of anything committed or shared.                                                                                                                                                                              | The Go Au Pair sample held a family's medical data.                                                    |
| **Never deploy to production** in this workflow; production is a separate, client-approved release.                                                                                                                                                                    |                                                                                                        |
| Report outcomes faithfully: what was verified (and how), what wasn't, what failed.                                                                                                                                                                                     |                                                                                                        |

## 2. Phases and gates

| #   | Phase                                                                                                                               | Output                                                                                     | Gate                                                 |
| --- | ----------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ | ---------------------------------------------------- |
| 1   | Setup + intake: tools, org, packages, client files                                                                                  | `workspace/.../org/`, notes                                                                | none (read-only)                                     |
| 2   | Discovery: every old-tool button, template, query, report, layout, Apex/VF/flow reference; templates and saved outputs; data checks | `workspace/.../org/{scan,templates,reports,schema}`                                        | none (read-only)                                     |
| 3   | Gap analysis + client questions                                                                                                     | A doc (Claude Docs or Word, ask) + `customers/<customer>/docs/instantdocs/gap-analysis.md` | **Gate A**: scope, signing, parallel run, priorities |
| 4   | Prove risks on a scratch template                                                                                                   | Test results in the doc                                                                    | **Gate B**: first sandbox writes                     |
| 5   | Build: Apex service + test, templates, publish, launcher LWC, "360" buttons, layout lines                                           | `customers/<customer>/main/default/`, `backups/.../instantdocs-templates/`                 | Approval per deploy / publish / layout               |
| 6   | Verify against old outputs, edge records, a non-admin user                                                                          | Diffs, page counts                                                                         | none (reads)                                         |
| 7   | Demo, clean-up, save                                                                                                                | `docs/instantdocs/README.md`, actions log, commit when asked                               | **Gate C**: delete list                              |
| 8   | Client feedback → plan (no changes)                                                                                                 | Plan + draft reply                                                                         | **Gate D**: user picks items                         |
| 9   | Production readiness                                                                                                                | Release checklist                                                                          | Client release process                               |

Details: `references/01-setup-and-intake.md` … `references/07-feedback-adobe-production.md`.

## 3. Engine quick card (x360dc 1.28.3; verify in each org)

Full list with evidence: `references/03-engine-rules.md`.

1. **Tags**: `{Field__c}`, `{Lookup__r.Name}`, child loop `{#Rel__r}…{/Rel__r}` (one level only), `{#Field}…{/Field}` /
   `{^Field}…{/Field}`, Apex data `{X360ID.key}` and `{#X360ID.list}{col}{/X360ID.list}`. **Tag case must equal the
   API name** (wrong case prints blank). Lookups print Ids → use `__r.Name`.
2. **Apex data** goes in `x360dc.DocumentGeneration.dispatch(List<Map<String,Object>>)` as JSON strings under
   `listOfWrapper` or `listOfObjectFields`. Same key in both → `listOfWrapper` wins.
3. **Wrapper data is ignored unless the template has a base-record field outside any loop.** Add a hidden `{Name}`
   (1 pt white) **inline in the last top-level paragraph**.
4. **Several documents → ONE dispatch call.** A second dispatch in the same transaction is dropped. Job id is 15
   chars; `x360dc__X360_Document_Manager__c.x360dc__Batch_Job_Id__c` has 18 → `LIKE '<15>%'`.
5. **Images**: `{#Pages(X360ID.key, 200)}{%page}{/}` with a ContentDocument Id. Not in a loop row, not in a nested
   table, not multi-MB originals (use the 720×480 rendition). `{%Img(url,w,h)}` only with top-level values / record
   fields, not in text boxes.
6. **Merging PDFs**: `{:appendPdf X360ID.key}` always appends **at the end**. Static first page → render it as an
   image with `{#Pages(X360ID.cover, 720)}`.
7. **Never nest an `{#X360ID…}` loop inside an `{#…__r}` loop.** `| filter:"…"` fails; use `{#cond}` sections.
8. **Raw e-sign text tags** (`{{…_es_:signer1:…}}`) fail inspection → supply them as `{X360ID.es_…}` values.
9. **Curly quotes** become straight → `<w:sym w:char="201C"/>`. No uppercase filter → `<w:caps/>`.
10. **Activation**: create inactive → upload ContentVersion (`Title=UploadedFromWord`, `FirstPublishLocationId=<template>`)
    → set `x360dc__Active_Version_Id__c` → `x360dc__IsActive__c=true`. Re-query to verify; REST PATCH silently did
    nothing in one org → `sf data update record`.
11. **InstantDocs must be authorised** per org (`/lightning/n/x360dc__Smart_Docs_Setup`); otherwise "Missing
    Salesforce refresh token" in `x360dc__Error_Log__c`.
12. **Output files belong to the InstantDocs-authorised user.** Engine-file housekeeping goes in a small, commented
    `without sharing` helper class.
13. **The Word add-in Preview never calls your Apex** and renders into the open document → judge only real generations.
14. **The Word add-in is the preferred way to build and publish templates.** Use the scripted/CLI route
    (`references/04`, `scripts/idocs.py publish`) only when the add-in can't do the job, and with approval. Where
    the official 360 InstantDocs docs (`official-docs/`) disagree with the KB, **the KB wins**
    (`references/03-engine-rules.md` §11: tags are case-sensitive; `Active_Version_Id__c` = ContentVersion Id; use
    the KB's API names). Facts marked "[Official docs, verify]" need a scratch test before you rely on them.

## 4. Tools

`scripts/README.md` lists every script. On macOS: `python3 products/instantdocs/kb/scripts/<script>.py`; for org
scripts set `IDOCS_ORG="<alias>"` and run them from `workspace/<customer>/instantdocs/` so `log/actions.log` lands
there. Copy client-specific adaptations into `workspace/<customer>/instantdocs/build/`, not into the KB.
Reference code: `reference-implementation/` (copy patterns; set `apiVersion` to the repo's `sourceApiVersion`, add
test classes, rename with the client prefix).

## 5. How to work and report

- Small verified steps; re-query after each org write and log it.
- One-line progress notes; findings go in the doc, not in chat.
- Plain language: what users click, what happens, what was verified (DocGen numbers), what is open.
- Client-facing write-ups: ask Word (.docx) or shared doc. Never include customer personal data.
- End of session: update `customers/<customer>/docs/instantdocs/README.md` and `actions-log.md`, refresh
  `backups/<customer>/instantdocs-templates/`, check deployed metadata against the customer folder; commit only when
  the user asks.

## 6. Where to look

| Need                                                               | File                                                                                                 |
| ------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| Repo rules and folder layout                                       | `products/instantdocs/README.md`                                                                     |
| Tools, org connection, client intake                               | `references/01-setup-and-intake.md`, `references/09-question-bank.md`                                |
| Discovery, gap analysis                                            | `references/02-discovery-and-gap-analysis.md`, `case-studies/goaupair-gap-analysis.md`               |
| Engine behaviour                                                   | `references/03-engine-rules.md`, `source-docs/x360dc-dev-spec-wrappers-images-merge.md`              |
| Conga conversion                                                   | `references/04-conga-to-instantdocs.md`                                                              |
| Build                                                              | `references/05-build.md`, `reference-implementation/`                                                |
| Verify, demo, clean-up, save                                       | `references/06-verify-demo-cleanup-save.md`                                                          |
| Feedback, Adobe Sign, production                                   | `references/07-feedback-adobe-production.md`                                                         |
| Errors                                                             | `references/08-troubleshooting.md`                                                                   |
| Standard buttons, wizard, bulk, Flow action                        | `references/05-build.md` §8, `official-docs/feature-user-guide.md`                                   |
| Package install / setup, permission sets, template sharing         | `official-docs/installation-setup-guide.md`, `references/07` §4                                      |
| Add-in UI, filters (`format`, `addDays`, `sumBy`, `calc`), globals | `official-docs/word-add-in-user-guide.md`, `references/03` §2                                        |
| File Sync / SharePoint                                             | `references/11-file-sync.md`                                                                         |
| Prompts that worked                                                | `references/10-prompts.md`                                                                           |
| How the projects went                                              | `case-studies/goaupair.md`, `case-studies/hero-fincorp.md`, `case-studies/session-log/` (local only) |
