#!/usr/bin/env node
// Guarded, synced deploy. The only supported way to deploy from this repo (Claude's hook blocks raw `sf project deploy start`).
//
//   node scripts/sync/deploy.mjs <paths…> [--yes] [--no-publish] [-- <extra sf flags>]
//   node scripts/sync/deploy.mjs --destructive <dir with empty package.xml + destructiveChanges*.xml> [--yes] [-- <extra sf flags>]
//
// Examples:
//   node scripts/sync/deploy.mjs customers/sandbox-runwal/main/default/classes/Foo.cls -- --test-level RunSpecifiedTests --tests FooTest
//   node scripts/sync/deploy.mjs customers/sandbox-runwal -- --dry-run
//
// What it does, in order:
//   1. Resolves the single customer folder and its org from customers/customers.json (no manifest, no -m).
//   2. Production: needs --yes (after the user confirmed) or an interactive confirmation.
//   3. Syncs with origin/main: refuses to deploy a stale copy, or one whose local edits collide with upstream changes.
//   4. Takes the customer's deploy lock (branch lock/<customer>), so two people can't deploy to one org at once.
//   5. Runs `sf project deploy start --target-org <org> --source-dir …`.
//   6. On success (and not --dry-run): commits exactly the deployed paths to main and pushes, so main = what is in the org.
//   7. Destructive: restores same-named files the CLI deleted in OTHER customer folders, then commits only this customer's deletions.
//   8. Releases the lock.

import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline/promises';
import { spawnSync } from 'node:child_process';
import * as s from './lib.mjs';

const argv = process.argv.slice(2);
const dd = argv.indexOf('--');
const own = dd >= 0 ? argv.slice(0, dd) : argv;
const sfExtra = dd >= 0 ? argv.slice(dd + 1) : [];

const flag = (name) => own.includes(name);
const yes = flag('--yes');
const noPublish = flag('--no-publish');
const destructiveIdx = own.indexOf('--destructive');
const destructiveDir = destructiveIdx >= 0 ? own[destructiveIdx + 1] : null;
const paths = own.filter((a, i) => !a.startsWith('--') && !(destructiveIdx >= 0 && i === destructiveIdx + 1));
if (destructiveIdx >= 0 && paths.length) {
  console.error('BLOCKED: --destructive takes only the folder holding package.xml + destructiveChanges*.xml.');
  process.exit(2);
}

const die = (msg, code = 1) => { console.error(`\nBLOCKED: ${msg}`); process.exit(code); };

// ---- 1. what and where ----
const FORBIDDEN = ['--manifest', '-x', '--metadata', '-m', '--source-dir', '-d', '--target-org', '-o', '--metadata-dir', '--single-package'];
const bad = sfExtra.filter((a) => FORBIDDEN.includes(a.split('=')[0]));
if (bad.length) die(`${bad.join(', ')} not allowed here: give paths positionally; the org comes from customers/customers.json.`);

const targets = destructiveDir ? [destructiveDir] : paths;
if (!targets.length) die('Give at least one path inside customers/<name>/ (or --destructive <dir>).', 2);
for (const t of targets) if (!fs.existsSync(path.resolve(t))) die(`Path not found: ${t}`, 2);

let customer, org;
try { ({ customer, org } = s.customerForPaths(targets)); } catch (e) { die(e.message, 2); }
const rel = targets.map(s.toRepoRelative);
const dryRun = sfExtra.includes('--dry-run');
const prod = s.isProd(customer, org);

const sfArgs = ['project', 'deploy', 'start', '--target-org', org];
if (destructiveDir) {
  const dir = path.resolve(destructiveDir);
  const pkg = path.join(dir, 'package.xml');
  if (!fs.existsSync(pkg)) die(`${destructiveDir} needs an empty package.xml next to the destructive changes file.`);
  if (/<types>/.test(fs.readFileSync(pkg, 'utf8'))) die('package.xml must be empty (no <types>) for a destructive deploy.');
  const pre = path.join(dir, 'destructiveChangesPre.xml');
  const post = fs.existsSync(path.join(dir, 'destructiveChangesPost.xml'))
    ? path.join(dir, 'destructiveChangesPost.xml')
    : path.join(dir, 'destructiveChanges.xml');
  if (!fs.existsSync(pre) && !fs.existsSync(post)) die(`No destructiveChanges.xml / destructiveChangesPre.xml / destructiveChangesPost.xml in ${destructiveDir}.`);
  sfArgs.push('--manifest', s.toRepoRelative(pkg));
  if (fs.existsSync(pre)) sfArgs.push('--pre-destructive-changes', s.toRepoRelative(pre));
  if (fs.existsSync(post)) sfArgs.push('--post-destructive-changes', s.toRepoRelative(post));
} else {
  for (const p of rel) sfArgs.push('--source-dir', p);
}
sfArgs.push(...sfExtra);

console.log(`\n${prod ? '*** PRODUCTION *** ' : ''}${dryRun ? 'VALIDATE' : 'DEPLOY'} -> ${org}   (customers/${customer})`);
rel.forEach((p) => console.log(`  ${p}`));

const touchesApex = rel.some((p) => /(\.cls|\.trigger|\/classes|\/triggers)$|\/classes\/|\/triggers\//.test(p) || p === `customers/${customer}`);
if (touchesApex && !sfExtra.includes('--test-level') && !sfExtra.includes('-l')) {
  console.log('  note: Apex may be included; repo rule is --test-level RunSpecifiedTests --tests <TestClass>.');
}

// ---- 2. production confirmation ----
if (prod && !dryRun && !yes) {
  if (!process.stdin.isTTY) die('Production deploy. Confirm with the user first, then re-run with --yes.', 3);
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  const a = await rl.question(`Type the customer folder name (${customer}) to deploy to PRODUCTION: `);
  rl.close();
  if (a.trim() !== customer) die('Cancelled.', 3);
}

// ---- 3. sync ----
s.ensureGitConfig();
const sync = s.syncWithRemote();
sync.messages.forEach((m) => console.log(`[sync] ${m}`));
if (!sync.ok) die('Repo is not in sync with origin/main (see above). Fix that first so you do not deploy over a teammate\'s change.');
const others = s.othersWip(customer);
if (others.length) {
  console.log(`[sync] warning: unpushed work in customers/${customer} by: ${others.map((o) => `${o.user} (${o.when})`).join(', ')}`);
}

// ---- 4. lock ----
let lock = null;
if (!dryRun) {
  try {
    lock = s.acquireLock(customer, rel.join(', ').slice(0, 300));
  } catch (e) {
    die(`${e.message}\nCannot take the deploy lock; not deploying.`);
  }
  if (!lock.ok) {
    const h = lock.holder || {};
    die(`${h.name || h.user} is deploying to ${customer} (since ${h.at || '?'}, expires ${h.expires || '?'}). Wait, or ask them. Stale lock: node scripts/sync/repo-sync.mjs unlock ${customer}`, 4);
  }
}

// ---- 5–7. deploy, publish ----
let code = 1;
try {
  const dirtyBefore = new Set(s.dirtyFiles());
  const r = spawnSync('sf', process.platform === 'win32' ? sfArgs.map((a) => `"${a}"`) : sfArgs, {
    cwd: s.ROOT,
    stdio: 'inherit',
    shell: process.platform === 'win32',
  });
  code = r.status ?? 1;

  if (destructiveDir) {
    // The CLI deletes local files with the same name in EVERY package directory. Put back the ones outside this customer.
    const deleted = s.git(['ls-files', '--deleted']).out.split('\n').filter(Boolean);
    const restore = deleted.filter((f) => !f.startsWith(`customers/${customer}/`) && !dirtyBefore.has(f));
    if (restore.length) {
      s.git(['checkout', '--', ...restore]);
      console.log(`[sync] restored ${restore.length} file(s) the CLI deleted in other folders.`);
    }
  }

  if (code === 0 && !dryRun && !noPublish) {
    const toCommit = destructiveDir
      ? [...rel, ...s.git(['ls-files', '--deleted', '--', `customers/${customer}/`]).out.split('\n').filter(Boolean)]
      : rel;
    const msg = `${destructiveDir ? 'destructive-deploy' : 'deploy'}(${customer}): ${rel.join(', ').slice(0, 120)}\n\n` +
      `Org: ${org}\nBy: ${s.userLabel()}\nsf flags: ${sfExtra.join(' ') || '(none)'}`;
    const p = s.publish(toCommit, msg);
    p.messages.forEach((m) => console.log(`[sync] ${m}`));
    if (!p.ok) console.log('[sync] WARNING: deployed but not pushed. Run `node scripts/sync/repo-sync.mjs pull` as soon as possible.');
  } else if (code !== 0) {
    console.log('[sync] deploy failed: nothing committed.');
  }
} finally {
  if (lock?.ok) s.releaseLock(customer, lock.sha);
}
process.exit(code);
