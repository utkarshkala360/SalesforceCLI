# 360 InstantDocs

Document generation inside Salesforce: Word templates with merge tags produce PDF or Word files from a record, with Apex "wrapper" data for anything the template can't reach. Most onboardings replace Conga Composer buttons and templates, often running in parallel with Conga for a while.

| | |
| --- | --- |
| Namespace | `x360dc` (managed package; engine rules verified on 1.28.3) |
| Customers using it | `customers/sandbox-century-real-estate`, `customers/prod-century-real-estate`, `customers/prod-trainsmart` |
| Skill | `/instantdocs-onboarding` ([`.claude/skills/instantdocs-onboarding/SKILL.md`](../../.claude/skills/instantdocs-onboarding/SKILL.md)) |
| KB origin | "InstantDocs Onboarding Kit", built from the Hero FinCorp and Go Au Pair projects (Nov–Dec 2026) on Windows, as a standalone project per client. Original files: `kb/_original-kit/`. |

## Rules in this repo

The KB was written for a standalone, Windows, one-repo-per-client setup. These rules add to `critical-instructions/`. Where the KB text says otherwise, do this:

| The KB says | Do this here | Why |
| --- | --- | --- |
| Deploy with `-m ApexClass:X`, `-m LightningComponentBundle:X` or `-x package.xml` | `.\scripts\deploy.ps1 customers\<customer>` or `sf project deploy start --source-dir customers/<customer>/main/default/<path> ... -o "<alias>"`. Never `-m` or `--manifest`. | Class names such as `InstantDocs*` repeat across customer folders; a deploy by name can pick another customer's file. |
| `--test-level NoTestRun`; test classes only before production (≥75%) | Every Apex class ships with its test class. Deploy with `--test-level RunSpecifiedTests --tests <TestClass>`, aim for ≥85%. Mock `x360dc.DocumentGeneration.dispatch` behind a small interface or `Test.isRunningTest()`. | `critical-instructions/apex.md`, `00-safety-and-deploy.md` |
| Retrieve with `sf project retrieve start -m ApexClass:X` into `build/sfdx` | Existing files: `.\scripts\retrieve.ps1 customers\<customer>`. New components: `.\scripts\retrieve-new.ps1 <customer> "ApexClass:X"`. For a drift check right before a deploy, retrieve to a scratch folder (`--output-dir workspace/<customer>/instantdocs/org/drift`) and diff it against the customer folder. | Otherwise files land in `force-app/` or overwrite local work. |
| A `build/` git repo per client with `sfdx/force-app` | Metadata goes in `customers/<customer>/main/default/`. No nested repos, no second `sfdx-project.json`. | One repo, one package directory per customer. |
| `apiVersion` 62.0 in every `-meta.xml` | Use `sourceApiVersion` from `sfdx-project.json` (67.0), unless the customer's org is older. | `critical-instructions/apex.md` |
| Org alias like `AcmeQA` | Log in with `-a "<Client> - Sandbox"` (or `- Production`). Org Guard then creates `customers/sandbox-<client>` and maps it. | Folder naming is `{env}-{alias}`. |
| Permission set = exactly what the client granted while testing | Our permission set grants only the new classes, LWC access and new fields. InstantDocs package permission sets are assigned separately, not copied into ours. | `critical-instructions/objects-and-fields.md` |
| "Git commit before every deploy" / "save everything" = git commit | Commit only when the user asks ("save everything" counts as asking). Before changing a shared class, retrieve it so the customer folder holds the org's version, and diff before deploying. | Shared repo on `main`. |
| `build/log/actions.log` | Scripts log to `workspace/<customer>/instantdocs/log/actions.log` (git-ignored). At each save, summarise org writes in `customers/<customer>/docs/instantdocs/actions-log.md`. | `*.log` is git-ignored. |
| `build/templates_live/` | `backups/<customer>/instantdocs-templates/`: the active file of each template, `templates.json`, and template-record backups before each publish. | Existing backup convention. |
| "Never deploy to production in this workflow" | Keep it: production is a separate, client-approved release. When it happens, the prod rules in `00-safety-and-deploy.md` apply (confirm every deploy and data change). | The stricter rule wins. |
| Windows: `%APPDATA%\npm\sf.cmd`, `py`, Git Bash `MSYS_NO_PATHCONV`, `topdf.ps1` (Word) | macOS: `sf`, `python3`, no path workarounds. Render .docx with `soffice --headless --convert-to pdf`. `install.ps1` isn't needed: the skill is already in `.claude/skills/`. | |
| Put the kit's `CLAUDE.md` in the client folder | Use `customers/<customer>/CLAUDE.md` (from `critical-instructions/templates/customer-CLAUDE.md`) and add an "InstantDocs" section: old tool, parallel or replace, sandbox alias, decisions at each gate. The kit's version is kept as `kb/_original-kit/CLAUDE.template.md` for reference. | Instruction hierarchy in the root `CLAUDE.md`. |

**Our KB wins over the official 360 InstantDocs docs** (`kb/official-docs/`) wherever they disagree; the known differences are in `kb/references/03-engine-rules.md` §11. The **Word add-in is the preferred way** to build and publish templates; the KB's scripted/CLI route is allowed when the add-in can't do the job.

Rules from the KB that apply as written: the org is read-only until the user approves each write; never touch the old tool in a parallel run; "360" in every new button label; no e-mail or e-sign sends in sandboxes with real addresses; layout changes are one added line on a freshly retrieved layout; back up the template record before every publish; test as a non-admin user.

## Per-customer layout

```
customers/<customer>/
  CLAUDE.md                        customer rules + InstantDocs section (mode, old tool, decisions)
  main/default/                    Apex service + test, LWC launcher, WebLinks, layout lines, permission set
  docs/instantdocs/
    README.md                      what users click, how it works, rebuild after a sandbox refresh, open items
    gap-analysis.md                (or a link to the shared doc)
    actions-log.md                 every org write: what, ids, when
backups/<customer>/instantdocs-templates/
  <template>.docx, templates.json, template-backup-<id>-<date>.json
workspace/<customer>/instantdocs/   git-ignored
  src/        client files as received (personal data stays here only)
  org/        read-only pulls: Conga templates, reports, schema, scan, drift checks
  build/      adapted scripts, converted templates and intermediates, generated PDFs
  log/        actions.log written by kb/scripts/idocs.py (run it from this folder)
```

## Knowledge base (`kb/`)

| Path | Covers |
| --- | --- |
| `references/01-setup-and-intake.md` | Tools, org connection, what to collect from the client |
| `references/02-discovery-and-gap-analysis.md` | Read-only org scan, data checks, gap-analysis structure, Gate A |
| `references/03-engine-rules.md` | Tag syntax, reach, wrappers, images, merging, publishing, files and users |
| `references/04-conga-to-instantdocs.md` | Conga URL parameters and tags → InstantDocs; conversion pipeline |
| `references/05-build.md` | Apex service, photos, templates, buttons, layouts, scratch tests |
| `references/06-verify-demo-cleanup-save.md` | Parity checks, demo script, clean-up, save |
| `references/07-feedback-adobe-production.md` | Client feedback, Adobe Sign, permissions, production checklist |
| `references/08-troubleshooting.md` | Every error met → cause → fix |
| `references/09-question-bank.md` | Client questions, gate decisions, FAQ |
| `references/10-prompts.md` | Prompts that worked, in order |
| `references/11-file-sync.md` | 360 File Sync: platforms, setup, SharePoint consent, cautions |
| `official-docs/` | The official 360 InstantDocs guides (install, features, Word/Excel add-in, File Sync, eSign), plus their known errors. **Our KB wins where they differ.** |
| `case-studies/` | Go Au Pair, Hero FinCorp, a real gap analysis; `session-log/` (local only, see below) |
| `scripts/` | `idocs.py` org helper, Conga converter, validators, PDF diff. See `scripts/README.md`. |
| `reference-implementation/` | Go Au Pair (standalone service + LWC launcher) and Hero (extending an existing controller). Copy patterns, not files. |
| `source-docs/` | Earlier guides: x360dc dev spec (wrappers, images, merge), team guide, Hero runbook and playbook |
| `_original-kit/` | The kit's own README, SKILL.md, CLAUDE.md template and Windows installer, unchanged |

**Local only (git-ignored, client material):** `kb/case-studies/session-log/` (redacted by pattern; may still hold client data) and `kb/reference-implementation/goaupair/templates_live/` (the client's real templates). Ask the kit's author for them if you don't have them.

`reference-implementation/goaupair/sfdx/sfdx-project.reference.json` was renamed from `sfdx-project.json` so the folder isn't treated as a separate SFDX project.
