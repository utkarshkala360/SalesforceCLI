# InstantDocs Onboarding Kit

A Claude Code skill and reference pack for onboarding clients onto **360 InstantDocs** (Salesforce package
`x360dc`). Usually that means replacing Conga Composer buttons and templates, often running in parallel with
the old tool. It was built from two complete projects:

- **Hero FinCorp** (Nov 2026): exact-parity Loan Agreement and LAP Application Forms, extending an existing controller.
- **Go Au Pair** (Dec 2026): a 3-part merged CCSA package with photos, plus 5 more documents, in about 4 hours.

Install it and your Claude Code knows the whole process: the engine rules that cost us days, the scripts, the Apex
patterns, the prompts that worked, the mistakes to avoid, and the full session log of both projects.

## Quick start

1. Install (once):
   ```powershell
   powershell -ExecutionPolicy Bypass -File ".\install.ps1"
   ```
   This copies `instantdocs-onboarding\` to `%USERPROFILE%\.claude\skills\` and checks your tools.
2. Put the client's files in a folder (the deck/screenshots of the current buttons, 1–3 sample output PDFs, any
   templates). Get sandbox access.
3. Start Claude Code anywhere and type:
   ```
   /instantdocs-onboarding client="Acme Corp" org=AcmeQA files="C:\Users\you\Downloads\Acme Onboarding\src"
   ```
   Claude connects to the org (it asks you to log in with `! "%APPDATA%\npm\sf.cmd" org login web -a AcmeQA -r https://test.salesforce.com`
   if needed). It reads everything, scans the org **read-only**, and comes back with a gap analysis, the client
   questions and the decisions it needs from you (Gate A).
4. Answer, approve each write when asked, and use the short phase prompts in
   `instantdocs-onboarding\references\10-prompts.md` ("start building", "build the other 5", "give me demo steps",
   "clean up", "save everything", "evaluate this client feedback, don't change anything").

## The process at a glance

| # | Phase | Gate |
|---|---|---|
| 1 | Setup + intake: tools, org connection, client files | read-only |
| 2 | Discovery: every old button, template, report, layout, Apex reference; sample outputs | read-only |
| 3 | Gap analysis + client questions | **A**: your decisions (parallel or replace, e-sign, scope) |
| 4 | Prove risky engine features on a scratch template | **B**: first sandbox writes |
| 5 | Build: Apex service, templates, publish, launcher, "360 …" buttons | approval per deploy/publish/layout |
| 6 | Verify against the old outputs, edge records, a non-admin user | |
| 7 | Demo, clean-up, save | **C**: delete list |
| 8 | Client feedback → plan of action (no changes) | **D**: you pick items |
| 9 | Production readiness | client's release process |

Rules Claude follows throughout: the org stays read-only until you approve each write; the old tool is never
touched in a parallel run; every new button has "360" in its label; no e-mail or e-sign sends in sandboxes with
real addresses; git commit before every deploy; nothing is deployed to production.

## What's inside

```
InstantDocs Onboarding Kit\
  README.md                  this file
  CLAUDE.md                  optional: drop into a client working folder (rules + pointer to the skill)
  install.ps1                installs the skill for Claude Code, checks prerequisites
  instantdocs-onboarding\    the skill
    SKILL.md                 entry point Claude reads: start, hard rules, phases/gates, engine quick card, where to look
    references\
      01-setup-and-intake.md          tools, org connection, what to collect, folder layout
      02-discovery-and-gap-analysis.md scan commands, data checks, the gap-analysis structure
      03-engine-rules.md              InstantDocs syntax, reach, wrappers, images, merging, publishing, files/users
      04-conga-to-instantdocs.md      Conga URL parameters and tags → InstantDocs; conversion pipeline
      05-build.md                     Apex service, photos, templates, buttons, layouts, deploy discipline, scratch tests
      06-verify-demo-cleanup-save.md  parity checks, where users find the PDF, demo script, clean-up, save
      07-feedback-adobe-production.md client feedback method, Adobe Sign mapping, permissions, production checklist
      08-troubleshooting.md           every error we hit → cause → fix
      09-question-bank.md             client questions, gate decisions, the user's FAQ with answers
      10-prompts.md                   one-click start, phase prompts, both projects' prompt sequences, lessons
    case-studies\
      goaupair.md, hero-fincorp.md    what happened, decisions, numbers, problems, lessons
      goaupair-gap-analysis.md        a real gap analysis + question list (template for yours)
      session-log\                    the full redacted session: every prompt, reply, command and error (~1.3 MB)
    scripts\                          generic tools (idocs.py org helper, Conga converter, validators, PDF diff) + README
    reference-implementation\
      goaupair\                       complete Apex/LWC/WebLinks, live templates, build scripts, git history
      hero\                           controller extension, data set + test, build scripts, checker tools
    source-docs\                      the earlier guides (dev spec for wrappers/images/merge, team guide, Hero runbook/playbook)
```

## Prerequisites

| Tool | Check |
|---|---|
| Claude Code (CLI, desktop or IDE) | `claude --version` |
| Salesforce CLI | `"%APPDATA%\npm\sf.cmd" --version` |
| Python 3.12+ with `lxml`, `pymupdf`, `pillow` | `py -c "import lxml, pymupdf, PIL"` (install: `py -m pip install lxml pymupdf pillow`) |
| Poppler (`pdftotext`, `pdfinfo`, `pdftoppm`) | `pdftotext -v` |
| Git | `git --version` |
| Anthropic **docx** skill (for `merge_runs.py`) | available in Claude Code's skills |
| Optional: Claude in Chrome, Word desktop | for looking at Setup pages / rendering .docx |

`install.ps1` checks all of these and tells you what's missing. It doesn't install anything except the skill folder.

## Privacy and what not to share

- The session logs, case studies and code were **redacted**: customer names, e-mails, phones, PAN/Aadhaar, loan
  account numbers, tokens and personal paths were replaced with placeholders. The redaction is pattern-based and
  can miss things, so skim before sharing **outside** the team. Keep the kit internal to 360.
- Client names (Hero FinCorp, Go Au Pair), org aliases and Salesforce record Ids are kept, because they make the
  steps traceable. Sample outputs with real customer data are **not** included and must never be.
- `reference-implementation/goaupair/templates_live` holds the client's real templates (letters include staff
  signature names and office phone numbers). Their file metadata was cleared. Treat them as client material.
- On a new project, keep the client's sample PDFs in that project's `src\` folder only.

## Keeping it up to date

- After each onboarding, add `case-studies/<client>.md` (same structure), new errors to `08-troubleshooting.md`,
  new engine behaviour to `03-engine-rules.md` (with the package version and the DocGen evidence), and useful
  prompts to `10-prompts.md`. Then re-run `install.ps1`.
- Engine rules were verified on x360dc **1.28.3**. Re-test the risky ones on a scratch template when the package
  version changes.
