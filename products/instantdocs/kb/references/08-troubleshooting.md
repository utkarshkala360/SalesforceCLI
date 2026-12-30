# 08 · Troubleshooting (symptom → cause → fix)

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

All of these happened in the two projects. Look up the exact text; the session logs have the full context
(`grep -n "<text>" case-studies/session-log/*.md`).

## Engine / generation

| Symptom or message | Cause | Fix |
|---|---|---|
| Error log: **"Missing Salesforce refresh token"**; activation resets; generation stays **Draft** | InstantDocs never authorised in this org | User opens InstantDocs Setup (`/lightning/n/x360dc__Smart_Docs_Setup`) and authorises; retry |
| "cannot be activated without Active Version" | Template created active without a version | Create inactive → upload version → set `Active_Version_Id__c` → `IsActive__c = true` |
| Template record unchanged after a REST PATCH, no error | `sf api request rest --method PATCH` no-op on this object (one org) | `sf data update record -s x360dc__Template__c -i <id> -v "…"`; always re-query |
| `No such column 'x360dc__Is_Active__c'` | Wrong field name | `x360dc__IsActive__c` |
| Inspection: "Could not copy from empty relsdoc" / "No section found" | Hand-built docx without `word/_rels/document.xml.rels` / `sectPr`+`pgSz` | Add the parts (see `scripts/make_package.py`) |
| Inspection: **"Template inspection failed: Cannot read properties of null (reading 'asText')"**; template deactivated right after publish | A required Word part is missing from the docx. Seen on Dropbox Sign SOW files that had no `word/webSettings.xml`, `footnotes.xml` or `endnotes.xml` (every docx that passed had all three) [HR Org, Dec 2026] | Add minimal parts with a relationship and a content-type override for each, then republish. Which part is required is **unconfirmed**: the re-inspection returned 502, so check `idocs.py templates` after a real generation |
| `dispatch` → **"Maximum InstantDocs Credit limit is reached !"** (`idocs.py dispatch` crashes with `KeyError: 'result'`) | The org has used up its InstantDocs credits; nothing is generated | Ask 360 for more credits. Run `sf apex run … --json` directly to see the real message [HR Org Sandbox 2, Dec 2026] |
| Error log: HTTP **502** on `/parse-salesforce-fields` after a publish | InstantDocs server didn't answer; the template stays Active **without having been inspected** | Republish later, or confirm with one real generation |
| Inspection fails on `{{…_es_…}}` | Raw Adobe Sign text tags | Supply as `{X360ID.es_…}` text values |
| All `X360ID` values blank, record fields fine | Template has no base-record field outside loops | Hidden `{Name}` inline in the last top-level paragraph |
| One scalar shows the wrong value | Same key in `listOfObjectFields` and `listOfWrapper` | `listOfWrapper` wins; use one map |
| Second document of the run never appears | Second `dispatch` call in the same transaction | One dispatch with several maps |
| Job id not found in the manager | 15 vs 18 characters | `LIKE '<first 15>%'` |
| Reading the job id gives garbage | Parsed the echoed source line | Read only `USER_DEBUG` lines |
| **"Template rendering failed: Maximum call stack size exceeded"** (Composite Graph Failure, HTTP 500) | `{#Pages}` inside a nested table, or multi-MB images | Paragraph-mode slots; 720×480 previews; originals only ≤ 2.5 MB |
| Images in a loop row render nothing | `{#Pages(rowField)}` inside a loop | Fixed slots with top-level keys |
| `%Img` prints nothing | In a text box / X360ID value inside an Apex loop / expired pre-signed URL | Floating table; top-level key; check `X-Amz-Date`+`X-Amz-Expires` |
| Generation **"Multi error"** | `{#X360ID.scalar}` sections around `%Img` inside an X360ID loop; filters on a managed-package files relationship | Remove the section; filter in Apex |
| **"general exception"** on generate | `{#X360ID…}` loop nested inside `{#…__r}` loop | Keep data-set loops top-level |
| "scope parser failed to compile" | `| filter:"…"` | `{#cond}` sections inside the loop |
| A field prints blank, no error | Tag case ≠ API name, or field missing from Object Query, or the user has no read access and chose "Continue Anyway" on the Field Access Warning [Official docs] | `validate_tags.py`; rebuild query with `make_query.py`; grant FLS |
| Merge tag printed raw in the output | Field doesn't exist, or the user can't read it [Official docs] | Check the API name and FLS |
| "Package is not active" | License inactive or expired [Official docs] | App Config → License Manager → Sync / Authorize |
| HTTP callout error / server unreachable | Remote Site Setting `x360InstantDocs` missing or inactive [Official docs] | Activate it; check `x360dc__Error_Log__c` |
| "Template not found" / "No active version" | Template inactive or no active file version [Official docs] | `IsActive__c`, `Active_Version_Id__c` (a ContentVersion Id) set; re-query |
| A lookup prints an Id | Lookup field instead of relationship | `{Lookup__r.Name}` |
| `Account.Name` blank (Person Accounts) | Compound name | Use a custom name field / formula |
| Curly quotes come out straight | Engine normalises text quotes | `<w:sym w:char="201C"/>` runs (`polish.py`) |
| `{:appendPdf}` content lands at the end, not where the tag is | By design | Cover as image at the top; parts appended in order |
| Labels/table pushed to page 2, blank last page | Anchor `{Name}` added as a new paragraph | Append the anchor run to the last top-level paragraph |
| Workshop documents empty | Filter value 18-char Id, text field stores 15 | `id15(recordId)` |
| `<br>` in addresses | Reports API returns line breaks as `<br>` | Replace with `\n` in the report runner |
| Dates differ from the old output | Old tool's formats (`M/d/yyyy 12:00:00 AM`, `MMMM d, yyyy`, `M/d/yy`) | Format in Apex (`congaDate`, `commonWrapper`) |

## Files, users, permissions

| Symptom | Cause | Fix |
|---|---|---|
| "Cover sheet file not found" for some users (even admins) | User-mode file query only returns owned/shared files | Look up template assets via `ContentDocumentLink` on the template in a `without sharing` class |
| Staff user's run leaves part PDFs and 3 manager rows | Output files are owned by the InstantDocs-authorised user; `delete as user` fails; the page swallows the error | Do engine-file clean-up in system mode, tightly filtered; log failures |
| "InstantDocs Manager shows three documents per click" | Part documents of a multi-step run | Delete part manager rows after the package completes |
| Generated PDF "can't be found" on the record | Layout has no Files / Notes & Attachments list (old tool posted to Chatter) | Add the Files related list (approved, one line) |
| Photo preview is HTML, not an image | `PageReference.getContent()` in a Lightning session (relative URL hits the Lightning domain) | Queueable + org domain URL; magic-byte check |
| "You have uncommitted work pending" | Callout (`getContent`) after DML | All reads first, then insert; separate transactions per chunk |
| `ConnectApi.Files…` not available | Not exposed in that org/edition | `PageReference.getContent` of the rendition URL |

## Standard buttons and wizard [Official docs]

| Symptom | Cause | Fix |
|---|---|---|
| No templates in the wizard / bulk dropdown | Template inactive, wrong `SObject_Name`, object not enabled in Salesforce Object Support, or **no Sharing Rule** on `x360dc__Template__c` for the user | Check all four; see `05` §8 |
| "Record Id is missing in the button configuration" | URL button lacks `c__recordId={!Obj.Id}` | Fix the button URL |
| "Execution mode is missing" | No `c__mode` | Add `&c__mode=auto` or `&c__mode=view` |
| "Template Id is missing" | `c__mode=auto` without `c__templateId` | Add the template Id, or use `view` |
| InstantDocs app not in App Launcher | Permission set not assigned, or no re-login | Assign `X360_InstantDocs_User`/`_Admin`; log out and in |
| License stays "Inactive" after Authorize | Browser blocked the OAuth popup | Allow popups for the Salesforce domain; retry |
| Word add-in can't sign in | Permission set or External Client App / OAuth policy | Assign the permission set; check the ECA |
| Quick Action / list button not visible | Not on the layout / list view button layout | Add it (retrieve layout first, one line) |
| Bulk batch partly failed | One chunk failed | Filter Document Manager by Failed + batch job id; check Error Log; regenerate only those |

## CLI, shell, tooling (Windows)

| Symptom | Cause | Fix |
|---|---|---|
| `sf: command not found` in Git Bash | sf not on the bash PATH | `"$APPDATA/npm/sf.cmd"` (or call from PowerShell) |
| `sf api request rest "/services/…"` → NOT_FOUND / mangled path | Git Bash path conversion | `MSYS_NO_PATHCONV=1`, or no leading slash (`"services/data/…"`) |
| Values end with `\r`, comparisons fail | Windows line endings from the CLI | `tr -d '\r'` |
| `\n` in Apex/Python became a real newline; `\\` collapsed | Bash heredoc | Write such files with the Write tool |
| `ModuleNotFoundError: lxml` / `pymupdf` | Different interpreter, or `python -I` hides user site-packages | Use the interpreter that has them (`py` launcher); run without `-I` for your own scripts |
| `deploy validate` rejects NoTestRun | Validate needs tests | `sf project deploy start --dry-run` in sandboxes |
| A FlexiPage won't deploy (unrelated filter error) | Broken metadata already in the org | Deploy the other pages; report the broken one |
| Edit refused: "file modified since read" | File changed on disk (user or another tool) | Re-read, then edit |
| Writing a token/credential to a file is blocked | Safety classifier | Don't store tokens; let the CLI hold auth |
| `sleep N` blocked in Claude Code | Harness rule | Use background runs / Monitor, or poll with a bounded loop inside one script |
| Word for the web inside Chrome can't be driven by element search | The editor is a canvas frame | Edit the .docx file instead; use the browser only to look |

## Layout / Word for the web (Hero)

| Symptom | Cause | Fix |
|---|---|---|
| Extra pages / huge row in Word for the web only | 1638 pt space (`w:sz=3276`) in an empty run | Normal size |
| Blank page | Spacer paragraphs, section break on its own paragraph, bottom margin 0 + typed page number | Remove spacers; page-break-before; footer page number |
| Watermark missing on the web | Rotated text box | Un-rotate / flat text |
| Heading alone at page bottom; box split | No keep-with-next / keep-lines | Set them on heading and box paragraphs |
| Date wraps "10-12-" / "2026" | Box padding too large | Reduce side padding slightly |
| Preview overwrote a good file | Add-in Preview renders into the open document (active SF version) | Never preview in your master copy; judge real generations |
