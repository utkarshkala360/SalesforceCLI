// Shared helpers for repo sync: git plumbing, customer resolution, locks, WIP backups.
// Used by repo-sync.mjs (CLI), deploy.mjs (guarded deploy) and claude-hook.mjs (Claude Code hooks).
// Plain Node (no dependencies) so it runs anywhere the Salesforce CLI runs: macOS, Windows, Linux.

import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
export const REMOTE = 'origin';
export const MAIN = 'main';
export const LOCK_TTL_MINUTES = 45;
export const WIP_PREFIX = 'wip/';
export const LOCK_PREFIX = 'lock/';

// ---------- git ----------

export function git(args, opts = {}) {
  const r = spawnSync('git', args, {
    cwd: ROOT,
    encoding: 'utf8',
    timeout: opts.timeout ?? 60_000,
    input: opts.input,
    maxBuffer: 64 * 1024 * 1024,
    // Never hang waiting for a credential prompt inside a hook.
    env: { ...process.env, GIT_TERMINAL_PROMPT: '0', ...(opts.env || {}) },
  });
  return {
    ok: r.status === 0,
    code: r.status,
    out: opts.raw ? (r.stdout || '') : (r.stdout || '').trim(),
    err: ((r.stderr || '').trim() || (r.error ? String(r.error) : '')).trim(),
  };
}

export function gitOk(args, opts) {
  const r = git(args, opts);
  if (!r.ok) throw new Error(`git ${args.join(' ')} failed: ${r.err || r.out}`);
  return r.out;
}

export function gitDir() {
  return path.resolve(ROOT, gitOk(['rev-parse', '--git-dir']));
}

export function currentBranch() {
  return git(['rev-parse', '--abbrev-ref', 'HEAD']).out;
}

export function fetchRemote() {
  return git(['fetch', '--prune', REMOTE], { timeout: 45_000 });
}

export function aheadBehind() {
  const r = git(['rev-list', '--left-right', '--count', `HEAD...${REMOTE}/${MAIN}`]);
  if (!r.ok) return { ahead: 0, behind: 0 };
  const [ahead, behind] = r.out.split(/\s+/).map(Number);
  return { ahead, behind };
}

/** Files with uncommitted changes (modified, staged, untracked, deleted), repo-relative, forward slashes. */
export function dirtyFiles() {
  const r = git(['status', '--porcelain=v1', '-z', '--untracked-files=all'], { raw: true });
  if (!r.ok || !r.out) return [];
  const parts = r.out.split('\0').filter(Boolean);
  const files = [];
  for (let i = 0; i < parts.length; i++) {
    const entry = parts[i];
    const xy = entry.slice(0, 2);
    files.push(entry.slice(3));
    if (xy[0] === 'R' || xy[0] === 'C') i++; // next part is the rename source
  }
  return files;
}

/** Files changed on origin/main since the merge base (what a pull would bring in). */
export function incomingFiles() {
  const r = git(['diff', '--name-only', `HEAD...${REMOTE}/${MAIN}`]);
  return r.ok && r.out ? r.out.split('\n') : [];
}

export function userSlug() {
  const email = git(['config', 'user.email']).out;
  const name = git(['config', 'user.name']).out;
  const raw = (email && email.split('@')[0]) || name || os.userInfo().username || 'unknown';
  return raw.toLowerCase().replace(/[^a-z0-9._-]+/g, '-').replace(/^-+|-+$/g, '') || 'unknown';
}

export function userLabel() {
  return git(['config', 'user.name']).out || userSlug();
}

/** Sync hooks run unless paused on this machine: `git config repo-sync.enabled false` (resume: `repo-sync.mjs enable`). */
export function hooksEnabled() {
  return git(['config', '--local', 'repo-sync.enabled']).out !== 'false';
}

/** One-time local git settings that make syncing predictable. Idempotent. */
export function ensureGitConfig() {
  const want = { 'pull.rebase': 'true', 'rebase.autoStash': 'true', 'fetch.prune': 'true', 'push.autoSetupRemote': 'true' };
  for (const [k, v] of Object.entries(want)) {
    if (git(['config', '--local', k]).out !== v) git(['config', '--local', k, v]);
  }
}

// ---------- sync ----------

/**
 * Bring main up to date with origin/main and push any local commits.
 * Never touches a working-tree file that also changed upstream: it stops and explains instead.
 * Returns { ok, offline?, messages: string[] }.
 */
export function syncWithRemote({ push = true } = {}) {
  const messages = [];
  const f = fetchRemote();
  if (!f.ok) return { ok: false, offline: true, messages: [`Could not reach ${REMOTE}: ${f.err.split('\n')[0]}`] };

  const branch = currentBranch();
  if (branch !== MAIN) {
    return { ok: true, messages: [`On branch '${branch}', not '${MAIN}': skipped auto-sync.`] };
  }
  if (git(['rev-parse', '--verify', '--quiet', 'REBASE_HEAD']).ok || fs.existsSync(path.join(gitDir(), 'rebase-merge'))) {
    return { ok: false, messages: ['A rebase is in progress. Finish it (`git rebase --continue`) or abort it (`git rebase --abort`) first.'] };
  }

  let { ahead, behind } = aheadBehind();
  if (behind > 0) {
    const dirty = new Set(dirtyFiles());
    const overlap = incomingFiles().filter((p) => dirty.has(p));
    if (overlap.length) {
      return {
        ok: false,
        messages: [
          `origin/${MAIN} has ${behind} new commit(s) that change files you have also changed locally:`,
          ...overlap.slice(0, 20).map((p) => `  ${p}`),
          ...(overlap.length > 20 ? [`  …and ${overlap.length - 20} more`] : []),
          'Not pulling, so your edits are safe. Reconcile: commit your change, then `git pull --rebase` and resolve the conflicts (or ask Claude to help).',
        ],
      };
    }
    const r = ahead === 0
      ? git(['merge', '--ff-only', `${REMOTE}/${MAIN}`])
      : git(['rebase', '--autostash', `${REMOTE}/${MAIN}`]);
    if (!r.ok) {
      if (ahead > 0) git(['rebase', '--abort']);
      return { ok: false, messages: [`Pull failed, local state left unchanged: ${r.err || r.out}`] };
    }
    messages.push(`Pulled ${behind} commit(s) from ${REMOTE}/${MAIN}.`);
    ({ ahead, behind } = aheadBehind());
  }

  if (push && ahead > 0) {
    const p = git(['push', REMOTE, `HEAD:${MAIN}`], { timeout: 60_000 });
    if (!p.ok) {
      messages.push(`Push of ${ahead} local commit(s) failed: ${p.err.split('\n')[0]}`);
      return { ok: false, messages };
    }
    messages.push(`Pushed ${ahead} local commit(s) to ${REMOTE}/${MAIN}.`);
  }
  if (!messages.length) messages.push(`Up to date with ${REMOTE}/${MAIN}.`);
  return { ok: true, messages };
}

/** Commit exactly these paths (adds, edits, deletions) on main, then sync. */
export function publish(paths, message) {
  if (currentBranch() !== MAIN) return { ok: false, messages: [`Not on '${MAIN}'; publish refused.`] };
  const rel = paths.map(toRepoRelative);
  git(['add', '-A', '--', ...rel]);
  const staged = git(['diff', '--cached', '--name-only', '--', ...rel]).out;
  const messages = [];
  if (staged) {
    const c = git(['commit', '-m', message, '--', ...rel]);
    if (!c.ok) return { ok: false, messages: [`Commit failed: ${c.err || c.out}`] };
    messages.push(`Committed ${staged.split('\n').length} file(s): ${message.split('\n')[0]}`);
  } else {
    messages.push('Nothing new to commit for these paths.');
  }
  const s = syncWithRemote();
  return { ok: s.ok, messages: [...messages, ...s.messages] };
}

// ---------- customers ----------

export function customerMap() {
  return JSON.parse(fs.readFileSync(path.join(ROOT, 'customers', 'customers.json'), 'utf8'));
}

export function toRepoRelative(p) {
  const abs = path.resolve(process.cwd(), p);
  return path.relative(ROOT, abs).split(path.sep).join('/');
}

/** The single customer folder every path belongs to; throws otherwise. */
export function customerForPaths(paths) {
  const map = customerMap();
  const found = new Set();
  for (const p of paths) {
    const parts = toRepoRelative(p).split('/');
    if (parts[0] !== 'customers' || !parts[1] || parts[1] === 'customers.json' || parts[1].startsWith('..')) {
      throw new Error(`'${p}' is not inside a customers/<name>/ folder.`);
    }
    found.add(parts[1]);
  }
  if (found.size !== 1) throw new Error(`Paths span several customers (${[...found].join(', ')}). Use one customer at a time.`);
  const customer = [...found][0];
  if (!map[customer]) throw new Error(`customers/${customer} has no org mapping in customers/customers.json.`);
  return { customer, org: map[customer] };
}

export function isProd(customer, org = '') {
  return /(^|-)prod(-|$)/i.test(customer) || /\bprod/i.test(org);
}

// ---------- per-customer deploy locks (branch lock/<customer> on the remote) ----------

function readLock(customer) {
  const ref = `refs/heads/${LOCK_PREFIX}${customer}`;
  const ls = git(['ls-remote', REMOTE, ref], { timeout: 30_000 });
  if (!ls.ok) throw new Error(`Cannot check deploy lock on ${REMOTE}: ${ls.err.split('\n')[0]}`);
  if (!ls.out) return null;
  const sha = ls.out.split(/\s+/)[0];
  git(['fetch', REMOTE, ref], { timeout: 30_000 });
  let info = {};
  try { info = JSON.parse(git(['log', '-1', '--format=%B', sha]).out); } catch { /* unreadable: treat as stale */ }
  return { sha, ...info };
}

/** Take (or renew) the deploy lock for a customer. Returns { ok, holder? }. */
export function acquireLock(customer, note = '') {
  const ref = `refs/heads/${LOCK_PREFIX}${customer}`;
  const me = userSlug();
  const current = readLock(customer);
  if (current && current.user !== me && current.expires && Date.parse(current.expires) > Date.now()) {
    return { ok: false, holder: current };
  }
  const now = new Date();
  const body = JSON.stringify({
    user: me,
    name: userLabel(),
    host: os.hostname(),
    customer,
    note,
    at: now.toISOString(),
    expires: new Date(now.getTime() + LOCK_TTL_MINUTES * 60_000).toISOString(),
  });
  const emptyTree = gitOk(['mktree'], { input: '' });
  const commit = gitOk(['commit-tree', emptyTree, '-m', body]);
  // Atomic: succeeds only if the remote ref is still what we just read (or still absent).
  const lease = `--force-with-lease=${ref}:${current ? current.sha : ''}`;
  const p = git(['push', '--no-verify', lease, REMOTE, `${commit}:${ref}`], { timeout: 30_000 });
  if (!p.ok) {
    const again = readLock(customer);
    return { ok: false, holder: again || { user: '(unknown)', note: p.err.split('\n')[0] } };
  }
  return { ok: true, sha: commit };
}

export function releaseLock(customer, sha) {
  const ref = `refs/heads/${LOCK_PREFIX}${customer}`;
  git(['push', '--no-verify', `--force-with-lease=${ref}:${sha}`, REMOTE, `:${ref}`], { timeout: 30_000 });
}

// ---------- WIP backups (branch wip/<user> on the remote) ----------

const stateFile = () => path.join(gitDir(), 'repo-sync-state.json');
const readState = () => { try { return JSON.parse(fs.readFileSync(stateFile(), 'utf8')); } catch { return {}; } };
const writeState = (s) => fs.writeFileSync(stateFile(), JSON.stringify(s, null, 2));

/**
 * Push a snapshot of all uncommitted work to wip/<user> without touching the working tree,
 * the index or the current branch. Deletes the remote WIP branch once the tree is clean.
 */
export function backupWip() {
  const branch = `${WIP_PREFIX}${userSlug()}`;
  const tmpIndex = path.join(gitDir(), 'repo-sync-wip-index');
  const env = { GIT_INDEX_FILE: tmpIndex };
  try {
    gitOk(['read-tree', 'HEAD'], { env });
    gitOk(['add', '-A', '.'], { env });
    const tree = gitOk(['write-tree'], { env });
    const headTree = gitOk(['rev-parse', 'HEAD^{tree}']);
    const state = readState();

    if (tree === headTree) {
      if (state.wipTree) {
        git(['push', '--no-verify', REMOTE, `:refs/heads/${branch}`], { timeout: 30_000 });
        writeState({ ...state, wipTree: null });
        return { ok: true, messages: [`Working tree clean; removed ${branch}.`] };
      }
      return { ok: true, messages: ['Working tree clean; nothing to back up.'] };
    }
    if (tree === state.wipTree) return { ok: true, messages: ['WIP unchanged since last backup.'] };

    const files = git(['diff', '--name-only', headTree, tree]).out.split('\n').filter(Boolean);
    const msg = `WIP snapshot by ${userLabel()} on ${os.hostname()} at ${new Date().toISOString()}\n\n${files.slice(0, 200).join('\n')}`;
    const commit = gitOk(['commit-tree', tree, '-p', 'HEAD', '-m', msg]);
    const p = git(['push', '--no-verify', '--force', REMOTE, `${commit}:refs/heads/${branch}`], { timeout: 60_000 });
    if (!p.ok) return { ok: false, messages: [`WIP backup push failed: ${p.err.split('\n')[0]}`] };
    writeState({ ...state, wipTree: tree });
    return { ok: true, messages: [`Backed up ${files.length} uncommitted file(s) to ${REMOTE}/${branch}.`] };
  } finally {
    fs.rmSync(tmpIndex, { force: true });
  }
}

/** Other people's WIP branches that touch a customer folder (or any customer folder when customer is omitted). */
export function othersWip(customer) {
  const me = `${REMOTE}/${WIP_PREFIX}${userSlug()}`;
  const refs = git(['for-each-ref', `refs/remotes/${REMOTE}/${WIP_PREFIX}`, '--format=%(refname:short)|%(committerdate:relative)']).out;
  const scope = customer ? `customers/${customer}/` : 'customers/';
  const hits = [];
  for (const line of refs.split('\n').filter(Boolean)) {
    const [ref, when] = line.split('|');
    if (ref === me) continue;
    const files = git(['diff', '--name-only', `HEAD...${ref}`, '--', scope]).out.split('\n').filter(Boolean);
    if (!files.length) continue;
    const customers = [...new Set(files.map((f) => f.split('/')[1]))];
    hits.push({ user: ref.slice(`${REMOTE}/${WIP_PREFIX}`.length), when, customers, files: files.length });
  }
  return hits;
}
