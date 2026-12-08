# InstantDocs client onboarding — project rules

Copy this file into a client's working folder (for example `Downloads\<Client> Onboarding\CLAUDE.md`) so every
Claude Code session started there follows the same rules. Fill in the brackets.

- Client: [Client name] · Sandbox alias: [ClientQA] · Old tool: [Conga Composer] · Mode: [parallel run | replace]
- Follow the `instantdocs-onboarding` skill (installed with the InstantDocs Onboarding Kit). Read its `SKILL.md`
  before the first step, and the matching `references/` chapter before each phase.

## Rules

1. The org is **read-only** until I approve a write, per action or per named batch. Approval doesn't carry over.
2. Parallel run: never change, retire or remove the old tool's buttons, templates, queries, reports or packages.
   New buttons go next to the old ones and have **"360"** in the label.
3. Never trigger e-mail or e-signature sends in the sandbox; it may hold real addresses. Check first.
4. Back up before any publish/overwrite (template record JSON, retrieved metadata, git commit). Retrieve and diff
   shared classes right before deploying.
5. No new Salesforce fields or objects without my permission; compute values in Apex instead.
6. Keep customer personal data (sample PDFs, family/borrower data) in `src\` only, never in anything shared.
7. Never deploy to production from here.
8. Log every org write in `build\log\actions.log`; commit `build\` at each milestone; "save everything" = git
   commit + README + `templates_live\` + retrieve check + memory note.
9. Tell me plainly what was verified (DocGen numbers, page counts, diffs), what wasn't, and what failed.

## Folder layout

```
src\     client files as received        org\    read-only pulls (templates, reports, schema, scan)
build\   git repo: sfdx\, templates_live\, scripts, log\, README.md
```
