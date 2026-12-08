#!/usr/bin/env node
// Repo sync CLI. Keeps every teammate's copy of this repo in step with origin/main.
//
//   node scripts/sync/repo-sync.mjs status                 what is local-only, what is upstream, who is working where
//   node scripts/sync/repo-sync.mjs pull                   pull origin/main safely and push local commits
//   node scripts/sync/repo-sync.mjs publish <paths…> -m "msg"   commit exactly these paths and push (e.g. after a retrieve)
//   node scripts/sync/repo-sync.mjs backup                 push uncommitted work to wip/<you> (does not touch your files)
//   node scripts/sync/repo-sync.mjs locks                  list deploy locks held on the remote
//   node scripts/sync/repo-sync.mjs unlock <customer>      release a lock you hold (or a stale one)
//   node scripts/sync/repo-sync.mjs pause | enable         stop / resume the automatic hooks on this machine

import * as s from './lib.mjs';

const [cmd, ...rest] = process.argv.slice(2);
const print = (r) => { r.messages.forEach((m) => console.log(m)); process.exitCode = r.ok ? 0 : 1; };

switch (cmd) {
  case 'pull':
    s.ensureGitConfig();
    print(s.syncWithRemote());
    break;

  case 'publish': {
    const mi = rest.findIndex((a) => a === '-m' || a === '--message');
    const message = mi >= 0 ? rest[mi + 1] : null;
    const paths = rest.filter((_, i) => mi < 0 || (i !== mi && i !== mi + 1));
    if (!paths.length || !message) {
      console.error('Usage: repo-sync.mjs publish <paths…> -m "message"');
      process.exit(2);
    }
    print(s.publish(paths, `${message}\n\nPublished by ${s.userLabel()} via repo-sync`));
    break;
  }

  case 'backup':
    print(s.backupWip());
    break;

  case 'status': {
    const f = s.fetchRemote();
    if (!f.ok) console.log(`(offline: ${f.err.split('\n')[0]})`);
    const { ahead, behind } = s.aheadBehind();
    const dirty = s.dirtyFiles();
    console.log(`Branch: ${s.currentBranch()}   ahead ${ahead} / behind ${behind} of ${s.REMOTE}/${s.MAIN}`);
    console.log(`Uncommitted files: ${dirty.length}`);
    const byTop = {};
    for (const p of dirty) {
      const k = p.startsWith('customers/') ? p.split('/').slice(0, 2).join('/') : p.split('/')[0];
      byTop[k] = (byTop[k] || 0) + 1;
    }
    Object.entries(byTop).sort().forEach(([k, n]) => console.log(`  ${k}  (${n})`));
    const others = s.othersWip();
    if (others.length) {
      console.log('Teammates with unpushed work (wip/ branches):');
      others.forEach((o) => console.log(`  ${o.user}  ${o.when}  ${o.customers.join(', ')}`));
    }
    break;
  }

  case 'locks': {
    const out = s.git(['ls-remote', s.REMOTE, `refs/heads/${s.LOCK_PREFIX}*`]).out;
    if (!out) { console.log('No deploy locks held.'); break; }
    for (const line of out.split('\n')) {
      const [sha, ref] = line.split(/\s+/);
      s.git(['fetch', s.REMOTE, ref]);
      let info = {};
      try { info = JSON.parse(s.git(['log', '-1', '--format=%B', sha]).out); } catch { /* ignore */ }
      const stale = info.expires && Date.parse(info.expires) < Date.now() ? '  (expired)' : '';
      console.log(`${ref.replace(`refs/heads/${s.LOCK_PREFIX}`, '')}: ${info.name || info.user} since ${info.at}${stale}`);
    }
    break;
  }

  case 'unlock': {
    const customer = rest[0];
    if (!customer) { console.error('Usage: repo-sync.mjs unlock <customer>'); process.exit(2); }
    const sha = s.git(['ls-remote', s.REMOTE, `refs/heads/${s.LOCK_PREFIX}${customer}`]).out.split(/\s+/)[0];
    if (!sha) { console.log('No lock held.'); break; }
    s.releaseLock(customer, sha);
    console.log(`Released lock on ${customer}.`);
    break;
  }

  case 'pause':
    s.git(['config', '--local', 'repo-sync.enabled', 'false']);
    console.log('Auto-sync hooks paused on this machine. Resume: node scripts/sync/repo-sync.mjs enable');
    break;

  case 'enable':
    s.git(['config', '--local', '--unset', 'repo-sync.enabled']);
    console.log('Auto-sync hooks enabled.');
    break;

  default:
    console.log('Usage: repo-sync.mjs status | pull | publish <paths…> -m "msg" | backup | locks | unlock <customer> | pause | enable');
    process.exitCode = cmd ? 2 : 0;
}
