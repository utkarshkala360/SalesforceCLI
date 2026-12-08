# Safety and deploy (applies to everything)

## Targeting the right org

- Work inside exactly one `customers/<customer>/` folder per task. Never copy files between customer folders without being asked.
- Before any deploy, retrieve or data command, confirm that the target org alias matches the folder in `customers/customers.json`.
- `prod-*` folders are customer production orgs. Confirm with the user before every deploy or data change to them.

## Deploying

- Deploy only with `node scripts/sync/deploy.mjs <paths in one customers/<customer>/ folder> [-- extra sf flags]` (or `scripts/deploy.ps1` / Org Guard, which call it). **Never use `--manifest` or `-m <Type:Name>`.** A hook blocks raw `sf project deploy start`.
  The wrapper syncs with origin/main first, takes the customer's deploy lock, deploys with `--source-dir`, and on success commits and pushes exactly the deployed paths, so `main` always matches what is in the orgs. For production it needs `--yes`, which you pass only after the user confirmed.
  _Why:_ every customer folder is a package directory and class names repeat across customers, so a deploy by manifest or name can pick another customer's file. This has already happened: Giftedson's webhook was pushed to Runwal.
- For destructive changes, pair `destructiveChanges.xml` with an empty `package.xml` in one folder and run `node scripts/sync/deploy.mjs --destructive <that folder>`. It restores same-named files the CLI deletes in other customer folders.
- After a deploy, retrieve the deployed component and diff it against the customer's file.
- Run the relevant tests on the deploy (`--test-level RunSpecifiedTests --tests <TestClass>`) whenever Apex changes.

## Retrieving

- New components: use `scripts/retrieve-new.ps1 <customer> "<Type:Name>"` so they land in the customer folder, not in `force-app/`.

## Production: zero side effects

- Before writing code that does DML on existing records in a prod org, list everything that fires on the objects it touches: active record-triggered flows, Apex triggers (including managed packages), workflow rules, assignment rules and drip campaigns. Report what you find before you ship.
  _Why:_ some orgs have flows that send email or WhatsApp on any update, with no ISCHANGED check.
- Put risky updates behind a setting that is off by default (Custom Metadata or Custom Setting).
- Prefer read-side logic over org-wide triggers. For example, avoid triggers on ContentDocumentLink.
- Keep a feature's footprint minimal: as few new classes and components as possible, and touch no existing metadata unless it is required.

## Keeping the repo in sync

Everyone works on `main`, and syncing is automatic. Don't work around it.

- Each Claude session starts by pulling origin/main and pushing local commits (SessionStart hook). If the hook reports a sync problem, tell the user before doing anything else, and don't deploy until it's fixed.
- A retrieve you keep is org state: publish it with `node scripts/sync/repo-sync.mjs publish <paths> -m "retrieve(<customer>): …"`.
- Uncommitted work is backed up to `wip/<user>` after every turn. If the session start lists a teammate's work in the same customer, mention it to the user before you change that customer.
- Never force-push `main`, and never resolve a sync conflict by discarding someone else's change. Ask the user.
