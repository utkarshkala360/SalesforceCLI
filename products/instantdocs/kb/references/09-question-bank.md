# 09 · Question bank

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

Three kinds of question come up: questions for the **client** (send once, as a list, in the gap-analysis doc),
**decisions for the user** (your colleague running the onboarding) at the gates, and questions the **user asks you**
during the work. Before sending anything to the client, try the sandbox first; most technical questions answer
themselves there (see §4).

## 1. Questions for the client

Pick the ones the deck, sample PDFs and the org did not answer. Group them under these headings and number them.
Go Au Pair's final list (11 questions) is in `case-studies/goaupair-gap-analysis.md`; Hero's are in
`case-studies/hero-fincorp.md`.

**Scope**
- Which documents/buttons are in scope? (List every old-tool button you found, with its layouts, and ask which
  ones they use. Go Au Pair's deck showed 1 button; the org had 8, and 4 of them were on no layout.)
- Are any of these documents also produced elsewhere (community/portal bundles, scheduled jobs, other launchers)?
- Pages in the sample that no template explains: where do they come from? (Go Au Pair page 33 was a staff-made
  Excel PDF attached to the e-sign agreement; Conga never made it.)
- Reports/queries in the button URL that no template uses: can we drop them?
- Do you want a straight copy of today's output, or changes? List the changes (new address, officer name, wording).

**Templates**
- Are these the current template versions (name + date)? Any wording changes planned?
- For images: is a time-limited public link acceptable, or must images stay inside Salesforce?
- For labels and name tags: which sheet product (brand, product number) do you print on?
- If there is no current tool: one fully filled sample per document + a mapping (label on the form → object.field).

**Data**
- Run conditions and their messages (for example a formula that blocks the button): confirm the rule and the text.
- Field updates the old tool does after a run (date stamps): keep them? Stamp on click or after success? Is the
  field audited or does it fire flows/triggers?
- Blank-data rules: what prints when a list is empty (blank form, "NA", hidden table)?

**E-signature** (only if the old button sends for signature)
- Draft or immediate send? (Check the org first: compare agreement dates with attachment dates.)
- Recipients and signing order, agreement name, message, reminders, signature type, data mapping, custom fields.
- Is the sandbox's e-sign account connected to the live account? Which test signers (with our own e-mails) can we use?

**Users and permissions**
- Which profiles use the button? A test user per profile, please.
- What permissions did you grant during testing (so we bundle them into one permission set)?
- Which users or groups should see which templates? (Needed for the Sharing Rule on `x360dc__Template__c`.)

**Standard features** (only if they'll use the package's own buttons, wizard or bulk tab)
- Bulk from a report: may we add the auto-number field `Filter_Number` the report source requires?
- Should users be able to e-mail the document from the wizard, and from which address?
- Do they need File Sync to external storage (SharePoint, Google Drive, S3…)? If so, who is the Microsoft Global
  Admin / SharePoint Admin (`11-file-sync.md`)?

**Testing and go-live**
- 3–5 test records covering the edge cases (no children / many children, photos / no photos, each record type),
  with the old tool's output for the same records if they have it.
- Who signs off, and is there a target go-live date?
- How do changes reach production (change sets, pipeline, or our team)?
- Is the old tool kept in parallel after go-live, or retired (and who retires it)?

## 2. Decisions for the user (internal, at the gates)

Ask these with AskUserQuestion, one batch per gate, recommended option first.

**Gate A (after the gap analysis)**
- Run in parallel with the old tool, or replace it? (Parallel → never touch the old buttons/templates.)
- E-signature: keep the client's provider (Adobe Sign / DocuSign) or move to another? In scope for the demo?
- Demo scope: the one document in the deck, or every document found in the org? (Go Au Pair: all 6.)
- Old tool side effects (date stamps, e-mails) in the demo: include or leave out? (Go Au Pair: left out.)
- Report format: Word (.docx) or a shared doc? (Hero: Word. Go Au Pair: Claude Doc.)
- May I connect the CLI to the sandbox, and whose login will it use?

**Gate B (before the first write)**
- May I create a scratch template, upload a test file and run test generations on record X?
- May I deploy classes A, B, C (list them) and add buttons to layouts L1, L2 (one added line each)?

**Per build step**
- Publish template T version N (backup taken; rollback = previous version id)?
- Deploy class C (retrieved and diffed just now; no one else changed it)?

**Gate C (clean-up)**
- Delete this list (N items: old template versions, test PDFs, part files, manager rows, scratch template)? Keep
  your own demo outputs?
- Add the Files related list to layouts X and Y so users can find the PDFs?

**Gate D (client feedback)**
- Which plan items should I do now? Shall I draft the reply in your voice?

## 3. Questions the user asked during the projects (and the answers)

| Question | Short answer | Where |
|---|---|---|
| "Do we really need to run the Conga button? Isn't the shared PDF & PPT sufficient?" | No need. The deck, the sample, the templates and report definitions in the org, and Conga's saved outputs (Attachments) cover it. Running it can e-mail real people. | Go Au Pair 1 Dec 19:43 |
| "Is there anything else that could break?" | Real e-mails in the sandbox (74k unmasked); InstantDocs never used in the org (not authorised, no classes); field-audit/flows on stamped fields; e-sign tags vs `{}` parser. | Go Au Pair 1 Dec 19:35 |
| "Is there anything that cannot be done by us?" | Engine limits (no grandchildren, no data-set loop inside a relationship loop), Word-only (no native charts), template size, regional fonts on the render server, combined outputs (later solved with `{:appendPdf}`). | Hero 28 Nov 16:00 |
| "Where is the Conga query getting the authorised signatory from?" | Read the Conga query (object, filters, row number); the records sit off another object, so an Apex data set with the same filter is needed. | Hero 28 Nov 15:52 |
| "Why was the address blank?" | The template read a field empty on all 498 loans; Conga chose the address by the account's preferred type → port that logic to Apex. | Hero 28 Nov 19:47 |
| "All fields mapped?" | Answer with a field-by-field table (old tag → new tag → source), what one generated document proves, and what only wrapper output proves; offer extra generations for unproven paths. | Hero 28 Nov 20:26 |
| "Have you activated the template?" / "activate" | Check `IsActive__c` and `Active_Version_Id__c` by re-query; activate only when asked. | Hero 29 Nov 07:25 |
| "Help me navigate to the object" / "steps to generate from there" | Open the record → actions menu ▾ → "360 …" → wait → Open PDF. Give the exact record link. | Hero 29 Nov 07:28 |
| "Where can I see the generated doc?" | Launcher's Open PDF; the record's Files (or Notes & Attachments) list; InstantDocs Manager tab. If the layout has no Files list, say so (Conga outputs showed via Chatter). | Both |
| "It throws an error that cover sheet file not found" | The asset was owned by the builder's user; user-mode file queries don't return it to others (even admins) → look it up via the template's ContentDocumentLink in system mode. Also remove leftovers from failed runs. | Go Au Pair 1 Dec 22:27 |
| "Expense table on the last page of the target is not visible" | That page is not produced by the old tool; staff attach it to the e-sign agreement later (found from agreement attachment dates). Ask whether to automate it. | Go Au Pair 1 Dec 22:37 |
| "InstantDocs Manager is saving three different docs for each generation" | Multi-step runs create part documents; delete the part manager rows after the package completes (one row per click). | Go Au Pair 1 Dec 22:43 |
| "What is this GAP for?" | The client's own abbreviation (Go Au Pair), used as a prefix for classes and template names; users only see "360 …" labels. Offer to rename. | Go Au Pair 1 Dec 22:50 |
| "Tell me steps to show this to (approver) / steps for the Word add-in" | Generate from the real button and share the PDF; the add-in is for viewing/editing templates (Insert → Add-ins → 360 InstantDocs → sign in to the sandbox). Don't judge output from add-in Preview. | Hero 28 Nov 17:19 |
| "ETA?" | Say what is done, what is running, what is left, with honest times. | Hero 29 Nov 10:52 |

## 4. Don't ask the client what the org can tell you

| Question | Where to look (read-only) |
|---|---|
| What the button does | WebLink URL (`SELECT Name, Url FROM WebLink WHERE Url LIKE '%Conga%'`), layouts, FlexiPages |
| Template files | `APXTConga4__Conga_Template__c` → Attachments/Files (download them) |
| Query/report filters | `APXTConga4__Conga_Merge_Query__c.APXTConga4__Query__c`; report describe (`sf api request rest "services/data/v62.0/analytics/reports/<id>/describe"`) |
| Run condition formula | Field describe (`calculatedFormula`) |
| Old outputs | `Attachment`/`ContentDocumentLink` on sample records (names like "Support Letter - …") |
| Draft vs send for e-sign | Agreement `CreatedDate` vs attachment dates vs `DateSigned` |
| Who uses the button | Record owners/creators of old outputs; profile assignments |
| Sandbox e-mail safety | `SELECT COUNT() FROM Contact WHERE Email != null AND (NOT Email LIKE '%.invalid')` |
