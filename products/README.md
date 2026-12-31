# Products

This folder holds the knowledge base (KB) for each 360 product we install and customise in customer orgs. It doesn't hold metadata: customer metadata stays in `customers/{env}-{alias}/`.

| Product | Folder | Namespace | What it is | Skill |
| --- | --- | --- | --- | --- |
| 360 InstantDocs | [`instantdocs/`](instantdocs/README.md) | `x360dc` | Document generation (Word templates → PDF/Word); often replaces Conga | `/instantdocs-onboarding` |
| Call Anchor | [`callanchor/`](callanchor/README.md) | none yet (custom webhook per customer); planned package `x360_callanchor` | Mobile call logging: the app posts each call to a Salesforce webhook | — |
| SMS App (TextSMS / WhatsApp) | [`sms-app/`](sms-app/README.md) | `tdc_tsw` (+ add-on `x360I`) | SMS, WhatsApp and other channels: sending, history, templates, opt-out, drips, iText surveys, reports | — |
| 360 CTI | [`cti/`](cti/README.md) | `tdc_360CTI` | Native Salesforce telephony: softphone, routing, IVR, voicemail, recordings, AI transcripts, call monitoring | — |

## Where things go

| What | Where | In git? |
| --- | --- | --- |
| Product knowledge: how it works, rules, gotchas, troubleshooting, reference code | `products/<product>/` | yes |
| Product rules that change how Claude works in this repo | `products/<product>/README.md`, section "Rules in this repo" | yes |
| Claude Code skill for a product workflow | `.claude/skills/<skill>/SKILL.md`, pointing to `products/<product>/kb/` | yes |
| Metadata deployed to a customer org | `customers/<customer>/main/default/` | yes |
| Customer-specific rules (which products, what to watch) | `customers/<customer>/CLAUDE.md` | yes |
| Customer-specific notes for a product (README of what was built, gap analysis, action log) | `customers/<customer>/docs/<product>/` | yes (no personal data) |
| Backups of org state before a change (templates, flows, CSVs) | `backups/<customer>/` | yes |
| Client files as received, raw org pulls, scratch build files | `workspace/<customer>/<product>/` | **no** (git-ignored) |

## Instruction order

1. Global rules: `critical-instructions/` (always).
2. Product rules: `products/<product>/README.md`, when the task touches that product.
3. Customer rules: `customers/<customer>/CLAUDE.md`.

A product KB was often written outside this repo (other machines, other folder layouts). Where its text disagrees with the global rules, the global rules win; each product README lists the known differences. If a product or customer rule conflicts with a global rule in a way the README does not settle, stop and ask.

## Adding a product

1. Copy `_template/` to `products/<product>/` and fill in `README.md`.
2. Put the KB files under `products/<product>/kb/`.
3. Add a row to the table above.
4. If the KB includes material from another repo or machine, read it all and list every clash with `critical-instructions/` in the README's "Rules in this repo".
5. Keep client personal data out. Anything that must stay internal and can't be redacted goes in `.gitignore`.
