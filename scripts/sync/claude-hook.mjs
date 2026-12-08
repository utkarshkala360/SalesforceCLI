#!/usr/bin/env node
// Claude Code hooks for repo sync (wired in .claude/settings.json).
//   session-start  pull origin/main, push local commits, tell Claude what is unsynced and who else is working where
//   pre-bash       block deploys that bypass scripts/sync/deploy.mjs; ask the user before production deploys
//   stop           back up uncommitted work to wip/<user> in the background
// A hook failure never blocks the session: on any unexpected error it exits 0 and says so.

import { spawn } from 'node:child_process';
import path from 'node:path';
import * as s from './lib.mjs';

const mode = process.argv[2];
const readStdin = async () => {
  let data = '';
  for await (const chunk of process.stdin) data += chunk;
  try { return JSON.parse(data || '{}'); } catch { return {}; }
};
const emit = (obj) => process.stdout.write(JSON.stringify(obj));

async function sessionStart() {
  const lines = ['## Repo sync (automatic)'];
  if (!s.hooksEnabled()) {
    lines.push('- PAUSED on this machine (git config repo-sync.enabled false): no auto pull, push or WIP backup. Remind the user; resume with `node scripts/sync/repo-sync.mjs enable`. Deploys still go through scripts/sync/deploy.mjs.');
    return emit({ hookSpecificOutput: { hookEventName: 'SessionStart', additionalContext: lines.join('\n') } });
  }
  try {
    s.ensureGitConfig();
    const r = s.syncWithRemote();
    lines.push(...r.messages.map((m) => `- ${m}`));
    if (!r.ok) {
      lines.push(r.offline
        ? '- Offline: work can continue, but do NOT deploy until a sync succeeds.'
        : '- SYNC PROBLEM: tell the user about this before doing anything else, and do not deploy until it is resolved.');
    }
    const dirty = s.dirtyFiles();
    if (dirty.length) {
      const customers = [...new Set(dirty.filter((p) => p.startsWith('customers/')).map((p) => p.split('/')[1]))];
      lines.push(`- ${dirty.length} uncommitted file(s) on this machine${customers.length ? ` (customers: ${customers.join(', ')})` : ''}. They are backed up to wip/${s.userSlug()} but are not on main.`);
    }
    const others = s.othersWip();
    if (others.length) {
      lines.push('- Teammates with unpushed work: ' + others.map((o) => `${o.user} in ${o.customers.join(', ')} (${o.when})`).join('; ') + '. Check with them before changing the same customer.');
    }
  } catch (e) {
    lines.push(`- Sync hook error: ${e.message}. Tell the user; do not deploy until \`node scripts/sync/repo-sync.mjs pull\` succeeds.`);
  }
  lines.push(
    '- Deploy only with `node scripts/sync/deploy.mjs <paths> [-- sf flags]` (it syncs, locks, deploys, then commits and pushes).',
    '- After a retrieve that you keep, publish it: `node scripts/sync/repo-sync.mjs publish <paths> -m "retrieve(<customer>): …"`.',
  );
  emit({ hookSpecificOutput: { hookEventName: 'SessionStart', additionalContext: lines.join('\n') } });
}

const DEPLOY_RAW = [
  /\bsf\s+project\s+deploy\s+(start|quick)\b/,
  /\bsf\s+deploy\s+metadata\b/,
  /\bsf\s+project\s+delete\s+source\b/,
  /\bsfdx\s+force:(source|mdapi):deploy\b/,
  /\bsfdx\s+force:source:delete\b/,
];

async function preBash() {
  const input = await readStdin();
  const cmd = String(input?.tool_input?.command || '');
  const deny = (reason) => emit({ hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'deny', permissionDecisionReason: reason } });

  if (!/scripts[\\/]sync[\\/]deploy\.mjs/.test(cmd) && DEPLOY_RAW.some((re) => re.test(cmd))) {
    return deny('Raw deploys are blocked in this repo. Use `node scripts/sync/deploy.mjs <paths inside one customers/<name>/ folder> [-- extra sf flags]` (or `--destructive <dir>`). It syncs with origin/main, takes the customer lock, deploys, and commits + pushes on success.');
  }
  const pushes = cmd.match(/\bgit\s+push\b[^;&|\n]*/g) || [];
  if (pushes.some((p) => /(\s--force(-with-lease)?\b|\s-f\b|\s\+\S)/.test(p) && !/\b(wip|lock)\//.test(p))) {
    return deny('Force-pushing shared branches is blocked. Use `node scripts/sync/repo-sync.mjs pull` to reconcile instead.');
  }
  if (/scripts[\\/]sync[\\/]deploy\.mjs/.test(cmd) && !/--dry-run/.test(cmd)) {
    const m = cmd.match(/customers[\\/]([^\\/\s"']+)/);
    if (m) {
      let org = '';
      try { org = s.customerMap()[m[1]] || ''; } catch { /* ignore */ }
      if (s.isProd(m[1], org)) {
        return emit({ hookSpecificOutput: { hookEventName: 'PreToolUse', permissionDecision: 'ask', permissionDecisionReason: `PRODUCTION deploy to ${org || m[1]}. Approve only if you have reviewed what is being deployed.` } });
      }
    }
  }
  // No output: normal permission flow applies.
}

async function stop() {
  const input = await readStdin();
  if (input?.stop_hook_active || !s.hooksEnabled()) return;
  // Detached so the user never waits on a network push at the end of a turn.
  const child = spawn(process.execPath, [path.join(s.ROOT, 'scripts', 'sync', 'repo-sync.mjs'), 'backup'], {
    cwd: s.ROOT, detached: true, stdio: 'ignore', windowsHide: true,
  });
  child.unref();
}

try {
  if (mode === 'session-start') await sessionStart();
  else if (mode === 'pre-bash') await preBash();
  else if (mode === 'stop') await stop();
} catch (e) {
  process.stderr.write(`repo-sync hook (${mode}) error: ${e.message}\n`);
}
process.exit(0);
