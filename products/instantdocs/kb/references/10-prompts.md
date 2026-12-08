# 10 · Prompts that worked

> **In this repo:** the "Rules in this repo" table in `products/instantdocs/README.md` overrides this file (deploy with `--source-dir`, never `-m`/`--manifest`; tests with every Apex deploy; `customers/` + `backups/` + `workspace/` instead of `src/ org/ build/`; macOS commands).

## 1. The one-click start

```
/instantdocs-onboarding client="<Client name>" org=<ClientQA> files="<folder with the client's deck, sample PDFs, templates>"
```

Claude then runs setup → discovery → gap analysis without stopping (all read-only) and comes back at Gate A with
the gap analysis, the client questions and the decisions it needs. Everything after that is one short prompt per
phase (§2). If the org is not connected yet, Claude asks you to run the login with the `!` prefix:
`! "%APPDATA%\npm\sf.cmd" org login web -a <ClientQA> -r https://test.salesforce.com`.

Without the skill installed, paste this instead:

```
We are onboarding <Client> onto 360 InstantDocs, replacing <Conga/…> in their sandbox (alias <ClientQA>).
Client files are in <folder>. Follow the InstantDocs onboarding kit in <path to kit>\instantdocs-onboarding
(read SKILL.md first). Run setup, discovery and the gap analysis read-only, then stop with the gap analysis,
client questions and the decisions you need from me. Do not change anything in the org until I approve.
```

## 2. Phase prompts (copy, fill in, send)

| Phase | Prompt |
|---|---|
| Gate A answers | "Instant Docs is replacing <tool> in this org, so signing stays with <Adobe Sign>. Everything must work the same as it did with <tool>. Run in parallel; don't touch <tool>. Demo scope: all <N> documents. Re-analyse after this." |
| Gate B | "Go ahead with the scratch template tests on <record>. Don't touch <tool>." |
| Build | "Skip <the date stamp> for now and start building. Create a separate button for 360 InstantDocs next to the <tool> one; put 360 in every button name." |
| More documents | "Yes, delete the test items and build the other <N> templates." |
| Demo prep | "Give me the steps to demonstrate generating the document so it looks like the target doc I shared." |
| Where is the file | "Where can users see the generated doc on the record?" |
| Clean-up | "Clean up: keep only the files that are needed, and remove the template versions that are not active. List the deletions first." |
| Save | "Save everything." (git commit, README, templates_live, retrieve check, memory) |
| Client feedback | "Evaluate this client feedback. Don't change anything, just have the plan of action ready." + paste |
| Hand-over guide | "Create an md file with instructions for my colleagues on <topic>." |
| Parity check | "Generate the doc again for <record> and check it against the observations and <tool>'s output." |

Words that mattered: **"do not make any changes"** (read-only), **"keep the plan of action ready"** (no
execution), **"in parallel"** (never touch the old tool), **"build locally"** (no org writes), **"publish/deploy
using CLI"** (an explicit approval for that one action).

## 3. The Go Au Pair sequence (about 4 hours from first prompt to 6 working documents)

All times UTC, 1–2 Dec 2026. Every prompt is quoted as typed (names redacted). Annotations in italics.

1. 18:59 "we have to onboard a new customer check the downloaded ppt & pdf I just downloaded."
   *Claude read the deck (slide images too) and the signed sample, and replied with: what the button does (table),
   what the sample shows, biggest risks, what to ask, and "Should I turn this into a gap analysis?"*
2. 19:01 "yes, create the gap analysis and questions doc" → 19:02 "before analysing for gaps connect cli with
   their sandbox" → (login with `!`) → 19:05 "logged in, go ahead"
   *Connecting the org before writing the gaps meant the doc was based on evidence: real report filters, all 8
   Conga buttons, InstantDocs installed but never authorised.*
3. 19:18 "Instant Docs is replacing conga in this org so yes signing will stay with adobe" → 19:19 "everything works
   same as it was with conga" → 19:20 "re-analyse after this"
   *Gate A decisions, given as three short messages.*
4. 19:34 "also we can use wrapper classes for merging three templates into one pdf and get images as well" →
   19:35 "all 6 templates also is there anything else that could break?"
   *The user knew the engine could merge; Claude found the real-e-mail risk (74k contacts).*
5. 19:43 "Do we really need to run conga button isn't shared pdf & ppt sufficient? Our priority is to get this doc
   generated not adobe sign for this demo, check the md i just downloaded"
   *The dev spec (`source-docs/x360dc-dev-spec-wrappers-images-merge.md`) settled wrappers, images and merging.*
6. 19:47 "skip the current time updation and start building create a separate button for 360 Instant docs"
   *Gate B + scope cut in one line.* Scratch tests T1–T5 ran 20:04–20:50 (after the user authorised InstantDocs:
   19:59 `! sf org open … x360dc__Smart_Docs_Setup`, 20:04 "try now").
7. 21:49 "yes delete them and build the other 5 templates"
   *CCSA was done; the other five were converted with the same pipeline in ~35 minutes.*
8. 22:24 "Give steps I need to follow to demonstrate the generation of the doc similar to the target doc I shared"
9. 22:27 "it throws an error that cover sheet file not found" → 22:28 "i did" (hard refresh)
   *First run by a different user → file-ownership bug → system-mode lookup.*
10. 22:37 "expense table on last page of the target document was not visible on the one i generated"
    *Not a bug: staff attach that page to the Adobe agreement later. Proved from attachment dates.*
11. 22:42 "where can they see the generated doc in any record?" → 22:43 "instant docs manager is saving three
    different docs for each generation"
12. 22:46 "perform a cleanup and keep only those files which are needed also remove templates that are not active"
    *All templates were active; "not active" meant old versions. Say what you understood.*
13. 22:50 "What is this GAP for?" → 23:00 "save everything"
14. Next day 12:34 "evaluate this feedback from client do not make any changes just keep the plan of action ready"
    + pasted feedback → evaluation table, 9-item plan, 5 questions, offer to draft the reply.

## 4. The Hero FinCorp sequence (Loan Agreement + LAP App Forms, 28–29 Nov 2026)

Abridged. The full list is in `case-studies/session-log/` (grep `- Dhruv$`).

- Context first: "fetch all the details you have on insta docs, from LMS or memory" → "i have downloaded an email and
  an md for your context" → "now connect using cli with this org <url>".
- Review: "pull V4 and check it against [Hero reviewer R]'s six points" → "with the given access and information
  would you be able to fix the templates of the docs if needed?" → "yes, build V5 locally do not make any change in
  the SB".
- Sources: "analyse the archive i just downloaded it contains templates and other details from Conga" → "transcribe
  and review this video <Teams working session>" → "yes, do the Loan Agreement comparison" → "build the corrected
  Loan Agreement locally and create a word file instead of md".
- Data questions: "where is conga query getting authorised signatory from?" → "check CLI and tell me if there is
  anything that cannot be done by us?" → "I meant to get the instadoc working just the same as conga".
- Parity rule: "make sure all the variables (records/fields) pulled from salesforce instead of static values same as
  conga, same value popups if the record is blank in our version".
- Word for the web rounds (v6–v10): "page no 3 is entirely blank" → "it's still there" → "table on 22 & 23 has row
  height almost equal to page" → "check APR watermark also" → "make changes directly in onedrive version" → "fix all
  of them in chrome and save there itself".
- Client observations: pasted list → "check observations in download folder word file" → "why was the address
  blank?" → "fix it in Yash's approach" → "let's fix everything first new observations have also been added".
- Approvals for writes: "I am not able to use add ins in word app, can you publish v14 directly using cli?" →
  "deploy the apex patch using cli, fix all of these issues and re generate same doc and check against the
  observations and Conga" → "All fields mapped?"
- Hand-over: "create an instructions.md for achieving the same for other conga docs too" (became
  `source-docs/hero-runbook-conga-to-instantdocs.md`).
- LAP App Forms: "now let's get back to LAP application" → "go ahead with the scratch template test" → "skip image
  and test everything else" → "have you activated the template?" → "activate" → "add a LAP App Form button …
  It should be in opportunities object … add generate LAP application button there" → "X360ID.customerPhotoUrl try
  this for images now" → "do not publish anything I'll tell other changes after demo too" → field fixes (mobile
  unmasking, pin codes, missing co-applicant address blocks, date padding) → "remove versions that are not in use".

## 5. What saved time

- **Connect the org before the gap analysis.** Evidence beats assumptions (filters, extra buttons, missing setup).
- **Give the engine spec early** (the dev spec md). It turned three "risks" into known patterns.
- **State the decisions plainly once** (replace vs parallel, signing provider, demo scope, "same as Conga").
- **Scratch tests before building** (one feature per test). Every later build step was right first time.
- **One converter pipeline + one Apex service + one launcher for all documents.** Docs 2–6 took ~35 minutes.
- **Generate through the same Apex as the button, from the CLI**, and diff against the old output automatically
  (Hero's 13/14-loan matrix with a checker).
- **"Save everything" at the end of each session** (git, README, templates_live, memory): the next session or a
  colleague starts from a clean state.

## 6. What caused rework (avoid it)

- **Judging output from Word add-in Preview / Word for the web** (Hero v6–v10): Preview used the active Salesforce
  version (the original template) and overwrote the open document twice. Generate through the button instead.
- **Not checking which version is active** before reviewing: the published version was the original template.
- **Testing only as the builder's admin user**: the cover sheet lookup and the part clean-up failed for other users.
- **Assuming where users will find the PDF**: the layouts had no Files list; Conga outputs showed via Chatter.
- **Images inside loops / text boxes / nested tables**: render nothing, fail, or crash the renderer.
- **Hand-editing template XML without an asserting script**: Hero's build scripts (K1, K2, … with checks) fixed this.
- **Ambiguous clean-up wording** ("templates that are not active"): repeat your reading back before deleting.
- **A colleague editing the same Apex class during the work**: retrieve + diff right before every deploy.
