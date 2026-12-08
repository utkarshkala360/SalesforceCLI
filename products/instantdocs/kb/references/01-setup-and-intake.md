# 01 · Setup and intake

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

## 1. Tools on the machine (Windows, as used in both projects)

| Tool | Used for | Check |
|---|---|---|
| Claude Code | everything | — |
| Salesforce CLI `sf` | queries, deploys, Apex runs, REST | `"%APPDATA%\npm\sf.cmd" --version` (not on the Git Bash PATH; call it by full path) |
| Python 3.12+ with `lxml`, `pymupdf`, `pillow` | template conversion, PDF checks | `py -c "import lxml, pymupdf, PIL"` (run scripts that need lxml **without** `-I` if lxml is a user install) |
| Poppler (`pdftotext`, `pdfinfo`, `pdftoppm`) | text diff, page counts, page images | `pdftotext -v` |
| Git | `build\` repo; commit before every deploy | `git --version` |
| Anthropic **docx** skill (`merge_runs.py`) | merge Word runs so `{{TAGS}}` are findable | ships with the docx skill (`…\skills\…\docx\scripts\merge_runs.py`) |
| LibreOffice or Word desktop | render .docx to PDF for a quick look (`scripts/topdf.ps1` uses Word) | optional |
| Claude in Chrome | click through the real button, Setup pages, Word for the web | optional |

Git Bash gotchas: `MSYS_NO_PATHCONV=1` before `sf api request rest "/services/..."` (otherwise the path is rewritten);
CLI output has Windows `\r` (strip with `tr -d '\r'`); heredocs collapse `\\` (write such files with the Write tool).

## 2. Connect the client's sandbox

```bash
# the user logs in (interactive) - suggest they run it with the ! prefix in Claude Code:
! "%APPDATA%\npm\sf.cmd" org login web -a ClientQA -r https://test.salesforce.com
#   or with My Domain:  --instance-url https://<mydomain>--<sandbox>.sandbox.my.salesforce.com
"%APPDATA%\npm\sf.cmd" org display -o ClientQA            # instance, user
"%APPDATA%\npm\sf.cmd" package installed list -o ClientQA # x360dc (InstantDocs), APXTConga4 (Conga), echosign_dev1 (Adobe Sign), dsfs (DocuSign)…
set IDOCS_ORG=ClientQA & py scripts\idocs.py check        # user, packages, templates, recent InstantDocs errors
```

Also confirm:
- the running user's profile (`SELECT Profile.Name FROM User WHERE Username = '<user>'`) — System Administrator was used;
- `x360dc.DocumentGeneration` exists: `sf data query --use-tooling-api -q "SELECT Name, NamespacePrefix FROM ApexClass WHERE NamespacePrefix='x360dc' AND Name='DocumentGeneration'"`;
- InstantDocs is **authorised** in the org (InstantDocs Setup tab). If `idocs.py errors` shows "Missing Salesforce
  refresh token", ask the user to authorise: `! "%APPDATA%\npm\sf.cmd" org open -o ClientQA -p /lightning/n/x360dc__Smart_Docs_Setup`;
- whose login the CLI uses (writes are attributed to that user);
- the standard setup from the official Installation guide (`../official-docs/installation-setup-guide.md` §4), all read-only
  checks [Official docs]: license Active/Trial in App Config → License Manager; `X360_InstantDocs_Admin` / `_User`
  assignments (`SELECT Assignee.Name, PermissionSet.Name FROM PermissionSetAssignment WHERE PermissionSet.NamespacePrefix='x360dc'`);
  Sharing Rules on `x360dc__Template__c`; the objects enabled under Salesforce Object Support; Remote Site Setting
  `x360InstantDocs` active. Supported editions: Enterprise, Performance, Unlimited, Professional, Developer (not
  Essentials); Lightning only.

## 3. What to collect from the client (ask once, as a list)

| # | Item | Why |
|---|---|---|
| 1 | The current setup: screenshots/deck of each document button (the full Conga URL), or admin access to read it | Every parameter is a requirement |
| 2 | 2-3 **real outputs** per document (PDF), ideally different record shapes, with the **record Id/number** behind each | The "truth" to diff against; generate from the same records |
| 3 | The current template files (Conga keeps them as Attachments on `APXTConga4__Conga_Template__c` — you can read them yourself) | Exact text, fonts, layout |
| 4 | Data rules: Conga queries / reports and filters, launcher Apex, "NA if blank" rules | Hidden filters cause most mismatches |
| 5 | Base object and where users click | Decides reach and button placement |
| 6 | Changes they want vs today (new address, officer name…) | So intended differences are not reported as bugs |
| 7 | Sandbox access, a test user per profile, who else is editing | Permissions differ by profile; concurrent edits |
| 8 | Output format (PDF/Word), file naming, where the file must appear | Template record settings, related lists |
| 9 | E-signature settings (recipients, message, reminders, draft vs send) | Parity of the send step |
| 10 | Scope: other buttons/templates in the org; community/portal use | Go Au Pair had 7 more Conga buttons than the deck showed |
| 11 | Test records covering edge cases; sign-off owner; go-live date; release path | Planning |

If the client has **no current tool**: ask for one fully filled sample per document plus a mapping sheet
(label on the form → object.field), agreed before building.

The deck + one signed sample + the org itself were enough for Go Au Pair: you do **not** need to run the old buttons
(and should not, if they send e-mails/e-sign requests). Conga's saved outputs are often already in the org as
Attachments (e.g. `SELECT Id, Name, ParentId FROM Attachment WHERE Name LIKE 'Support Letter - %'`).

## 4. Working folder (same layout in every project)

**In this repo** the layout is mapped as follows (full tree in `products/instantdocs/README.md`):
`src\` + `org\` → `workspace/<customer>/instantdocs/` (git-ignored); `build\sfdx` → `customers/<customer>/main/default/`;
`build\templates_live\` → `backups/<customer>/instantdocs-templates/`; `build\README.md` + `log\actions.log` →
`customers/<customer>/docs/instantdocs/`; `log\layout_backup\` → `backups/<customer>/layouts-<date>/`. No nested git repo.

Original standalone layout:

```
<Client> Onboarding\
  src\          client files as received (keep personal data here only)
  org\          read-only pulls: templates\, templates_other\, reports\*.json, schema\*.json, scan\ (weblinks, layouts, apex), conga_outputs\
  build\        git repo: Apex/LWC/WebLinks (sfdx\), converter scripts, templates_live\, log\actions.log, log\layout_backup\, README.md
```

Start `build\` as a git repo on day one; commit each milestone (the Go Au Pair history is in
`reference-implementation/goaupair/git-log.txt`).

## 5. First message back to the user (pattern that worked)

After reading the client files: who the client is, what the button/document does today (table: part → what it
does → what we need), what the sample shows, the biggest risks, what to ask the client, and one question:
"Should I turn this into a gap-analysis doc and a list of questions?" Then connect/scan the org before analysing
gaps (the user asked for that order explicitly).
