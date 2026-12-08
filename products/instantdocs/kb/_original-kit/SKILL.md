---
name: instantdocs-onboarding
description: End-to-end playbook for onboarding a client onto 360 InstantDocs (Salesforce managed package x360dc), usually replacing Conga Composer buttons and templates, with Apex data sets, images, multi-document PDFs and launch buttons, often running in parallel with the old tool. Use whenever someone asks to onboard or migrate a client to InstantDocs, convert Conga (or other) templates or buttons, do a gap analysis or client question list for document generation, build or debug InstantDocs templates, wrappers (X360ID), {#Pages}/{:appendPdf}, publish or activate templates, demo, clean up, hand over, answer client feedback, or prepare production. Built from two real projects (Hero FinCorp and Go Au Pair, Nov-Dec 2026).
---

# 360 InstantDocs client onboarding

This skill turns a client's current document setup (normally Conga Composer buttons + Word templates + reports/queries)
into working 360 InstantDocs documents in their Salesforce sandbox, with the same output, then supports demo,
client feedback and production. It is distilled from two complete projects; read `case-studies/` when you need to
see how a step went in practice, and `case-studies/session-log/` for every prompt, reply, command and error.

## 0. Start (the "one click")

The user normally types one line, for example:

```
/instantdocs-onboarding client="Acme Corp" org=AcmeQA files="C:\Users\me\Downloads\Acme Onboarding\src"
```

1. Read the arguments. If the org alias or the input folder is missing, ask once (one AskUserQuestion with all
   missing items) and then continue without further questions until the first approval gate.
2. Create the working folder `<files>\..\` → `build\` (git repo), `org\` (everything read from the org), `log\`.
   Use the same layout as `reference-implementation/goaupair` (see its README).
3. Run phases 1-3 below **read-only** and **without stopping**: environment check, discovery, gap analysis +
   questions. Then stop at Gate A with the gap analysis and the decisions you need.
4. Every later phase starts only after the user's go-ahead for that phase (see the gates).

## 1. Hard rules (never break these; they came from real incidents)

| Rule | Why |
|---|---|
| **The org is read-only until the user approves writes**, per action or per clearly named batch (deploy X, publish Y, delete Z). Approval for one action does not carry over. | Client sandboxes; other people work there. |
| **Never remove, retire or change the old tool** (Conga buttons, templates, queries, reports, packages) when the client asked for a parallel run. Add new buttons *beside* the old ones. | Go Au Pair: "We have to demonstrate InstantDocs running parallel". |
| **Label every new button/link with "360"** (e.g. "360 CCSA (InstantDocs)"). | So users can tell old and new apart. |
| **Real people in sandboxes.** Check `SELECT COUNT() FROM Contact WHERE Email != null` vs `... LIKE '%.invalid'`. Never trigger e-mail, e-sign sends or the old tool's send buttons in a sandbox with real addresses. | Go Au Pair QA had 74k real e-mails; Adobe Sign agreements had gone to real people. |
| **Never publish/activate/overwrite a live template, deploy Apex or delete anything without approval.** Back up first (template record JSON, retrieved metadata, git commit). | Hero: an add-in Preview overwrote a fixed copy twice. |
| **Git before every deploy; retrieve + diff right before deploying** shared classes. | Hero: a colleague edited the same controller in Setup during the work. |
| **Every CLI write shows as the authenticated user.** If that is a colleague's login, tell them. | Hero CLI was logged in as a colleague. |
| **No new Salesforce fields/objects** without permission. Compute values in Apex instead. | Client change control. |
| **Customer personal data stays out of anything shared** (signed samples, child/borrower data). | The Go Au Pair sample PDF held a family's medical data. |
| **Never deploy to production** in this workflow; production is a separate, client-approved release. | |
| Report outcomes faithfully: say what was verified (and how), what was not, and what failed. | |

## 2. The phases and their gates

| # | Phase | What you do | Output | Gate |
|---|---|---|---|---|
| 1 | Setup + intake | Check tools, connect/verify the org, list packages, read the client files | `org\`, notes | none (read-only) |
| 2 | Discovery | Find every old-tool button, template, query, report, layout, Apex/VF/flow reference; download templates and saved outputs; data checks | `org\scan`, `org\templates`, `org\reports`, `org\schema` | none (read-only) |
| 3 | Gap analysis + questions | Parameter-by-parameter table of the old button, gap table with effort, other buttons, risks to prove first, what else could break, client questions, next steps | A doc (Claude Docs or Word, per user) | **Gate A**: user decisions (scope, signing, parallel run, priorities) |
| 4 | Prove risks | Scratch template(s) to test each risky engine behaviour (tags, images, merge, wrappers) | Test results in the doc | **Gate B**: approval to write in the sandbox (scratch template, uploads, dispatch) |
| 5 | Build | Apex service + data sets, convert templates, publish/activate, launcher LWC + buttons + layout lines | `build\` repo, org changes logged | Per-action approvals (deploy, publish, layout) |
| 6 | Verify | Generate through the same Apex as the button; compare text/pages/images with old outputs; edge records; non-admin user | Diff results, page counts | none (reads) / approval for extra generations if asked |
| 7 | Demo, clean-up, save | Demo script, where users find the PDF, delete test artefacts (approved list), save repo + README + live templates | README, git commits, memory | **Gate C**: approval of the delete list |
| 8 | Client feedback | Evaluate point by point; plan of action; questions; no changes until approved | Plan + draft reply | **Gate D**: user picks plan items |
| 9 | Production readiness | Tests ≥75%, deployment package, templates + InstantDocs authorisation in prod, permission set, change log | Release checklist | Client release process |

Details per phase: `references/01-setup-and-intake.md` … `references/07-feedback-adobe-production.md`.

## 3. Engine quick card (x360dc 1.28.3 — verify in each org)

Full list with evidence: `references/03-engine-rules.md`. The ones that cost the most time:

1. **Tags**: `{Field__c}`, `{Lookup__r.Name}`, child loop `{#Rel__r}…{/Rel__r}` (one level only), if/if-not
   `{#Field}…{/Field}` / `{^Field}…{/Field}`, Apex data `{X360ID.key}` and `{#X360ID.list}{col}{/X360ID.list}`.
   **Tag case must equal the API name** (wrong case prints blank, no error). Lookups print Ids → use `__r.Name`.
2. **Apex data (wrappers)** go in `x360dc.DocumentGeneration.dispatch(List<Map<String,Object>>)` as JSON strings
   under `listOfWrapper` (lists + scalars) or `listOfObjectFields` (scalars). Same key in both → `listOfWrapper` wins.
3. **Wrapper data is ignored unless the template has at least one base-record field outside any loop.** If it has
   none, add a hidden `{Name}` (1 pt white) **inline in the last top-level paragraph**; a new paragraph can push
   floating tables to the next page / add a blank page.
4. **Several documents → ONE dispatch call** with several maps. A second dispatch in the same transaction is dropped.
   dispatch returns a 15-char job id; `x360dc__X360_Document_Manager__c.x360dc__Batch_Job_Id__c` has 18 → `LIKE '<15>%'`.
5. **Images**: `{#Pages(X360ID.key, 200)}{%page}{/}` with a ContentDocument Id (200 → 150 pt wide, aspect kept).
   Not inside a loop row, not inside a nested table ("Maximum call stack size exceeded"), not multi-MB originals
   (use the 720×480 rendition). `{%Img(url,w,h)}` works with top-level values / record fields, not in text boxes.
6. **Merging PDFs**: `{:appendPdf X360ID.key}` (ContentDocument Id of a PDF) always appends **at the end**. To put a
   static PDF page first, render it as an image with `{#Pages(X360ID.cover, 720)}`.
7. **Never nest an `{#X360ID…}` loop inside a `{#…__r}` loop** ("general exception"). `| filter:"…"` fails; use
   `{#cond}` sections inside the loop. `orderBy`/`limit` work.
8. **Raw e-sign text tags** (`{{…_es_:signer1:…}}`) fail template inspection → supply them as text values
   (`{X360ID.es_…}`) from the wrapper.
9. **Curly quotes** become straight → store as `<w:sym w:char="201C"/>`. No uppercase filter → `<w:caps/>` on the run.
10. **Activation**: create the template inactive → upload a ContentVersion (`Title=UploadedFromWord`,
    `FirstPublishLocationId=<template>`) → set `x360dc__Active_Version_Id__c` → `x360dc__IsActive__c=true`.
    Verify by re-querying; `sf api request rest --method PATCH` silently did nothing in one org → `sf data update record`.
11. **InstantDocs must be authorised** in each org (InstantDocs Setup tab `x360dc__Smart_Docs_Setup`). Before that,
    activation resets and generation sticks in Draft; `x360dc__Error_Log__c` says "Missing Salesforce refresh token".
12. **Output files are created by the InstantDocs-authorised user**, not the clicking user. User-mode deletes or
    queries of those files fail for normal users → do engine-file housekeeping in a `without sharing` inner class.
13. **The Word add-in Preview never calls your Apex**, renders into the open document and uses the active Salesforce
    version → never judge or publish from it; generate through the real button/Apex.

## 4. Tools in this skill

- `scripts/idocs.py` — `check`, `templates`, `errors`, `runs`, `download` (read-only); `create-template`, `upload`,
  `publish` (verified), `dispatch` (writes, logged to `./log/actions.log`). Set `IDOCS_ORG=<alias>`.
- `scripts/conga2idocs.py` + `polish.py` — Conga Word template → InstantDocs template (see `references/04-…`).
- `scripts/validate_tags.py`, `make_query.py` — tag/field validation with exact case; Object Query builder.
- `scripts/pdfdiff.py`, `cmp_pdf.py`, `static_diff.py`, `render.py`, `sheet.py` — compare and look at outputs.
- `scripts/README.md` lists every script with usage. `reference-implementation/` holds the complete Apex/LWC/WebLink
  code and templates of both projects; copy patterns from there instead of inventing new ones.

Environment (Windows): `sf` is `"%APPDATA%\npm\sf.cmd"` (not on the Git Bash PATH). In Git Bash set
`MSYS_NO_PATHCONV=1` for `sf api request rest "/services/..."`; strip `\r` from CLI output; write files that contain
backslashes with the Write tool, not a heredoc (Git Bash collapses `\\`).

## 5. How to work and report

- Work in small verified steps; after each org write re-query to prove it, and append it to `log/actions.log`.
- Keep the user posted with one-line progress notes; put findings in the doc, not in chat.
- Report in plain language: what users will click, what happens, what was verified (with record/DocGen numbers),
  what is open. Offer the next step as a question only when it needs a decision.
- Client-facing write-ups: ask whether they want Word (.docx) or a shared doc (Hero wanted Word; Go Au Pair used a
  Claude Doc). Never paste customer personal data into them.
- Save state at the end of each working session: git commit, README updated, memory note (what was done, ids,
  decisions, open items).

## 6. Where to look

| Need | File |
|---|---|
| Tools, org connection, what to ask the client | `references/01-setup-and-intake.md`, `references/09-question-bank.md` |
| Find the old tool's setup; write the gap analysis | `references/02-discovery-and-gap-analysis.md`, `case-studies/goaupair-gap-analysis.md` |
| Engine behaviour, syntax, limits | `references/03-engine-rules.md`, `source-docs/x360dc-dev-spec-wrappers-images-merge.md` |
| Conga parameters and tag conversion | `references/04-conga-to-instantdocs.md` |
| Apex service, templates, publish, buttons, layouts | `references/05-build.md`, `reference-implementation/` |
| Verify, demo, clean-up, save, hand over | `references/06-verify-demo-cleanup-save.md` |
| Client feedback, Adobe Sign, permissions, production | `references/07-feedback-adobe-production.md` |
| An error message or odd output | `references/08-troubleshooting.md` |
| Prompts that worked (and the order) | `references/10-prompts.md` |
| How the two projects went, decisions, outcomes | `case-studies/goaupair.md`, `case-studies/hero-fincorp.md` |
| Every prompt, reply, command and error | `case-studies/session-log/` (grep it) |
| Older guides these were built from | `source-docs/` (Hero runbook/playbook, team guide, dev spec) |
