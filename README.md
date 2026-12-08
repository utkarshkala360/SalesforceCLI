# Salesforce DX Project

Salesforce DX is a development approach that brings source-driven development, team collaboration, and continuous integration to the Salesforce Platform. Instead of working directly in an org through a web browser, you work with metadata as source files in a local DX project, track changes in version control, and deploy through automated processes.

This project template gets you started with the tools and structure you need to build Salesforce applications using source control, scratch orgs, and the Salesforce CLI.

## Prerequisites

Before you start, make sure you have:

- **Salesforce CLI** - Download from [developer.salesforce.com/tools/salesforcecli](https://developer.salesforce.com/tools/salesforcecli). See [Install Salesforce CLI](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_install_cli.htm) for details.
- **VS Code with Salesforce Extension Pack** - See [Installation Instructions](https://developer.salesforce.com/docs/platform/sfvscode-extensions/guide/install.html) for details. Includes the Agentforce Vibes extension.
- **A development org** - Sign up for a free Developer Edition org [here](https://developer.salesforce.com/signup).
- **Dev Hub enabled** (optional, required to create scratch orgs) - You can enable Dev Hub in your development org under Setup > Dev Hub. See [Provide Developers Access to Salesforce DX Tools](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_setup_dx_tools.htm).

## Project Structure

Your DX project follows this structure:

- **`force-app/main/default/`** - Your metadata source files live in this default package directory. You can configure additional package directories in the `sfdx-project.json` file.
- **`config/`** - Scratch org definitions and project settings
- **`scripts/`** - Automation scripts for common tasks
- **`sfdx-project.json`** - Project manifest that defines package directories, namespace, API version, and other project-level settings

See [Salesforce DX Project Configuration](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_ws_config.htm).

## Get Started

Ready to start developing? The [Get Started with Salesforce DX](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_get_started_dx.htm) guide walks you through your first project, from creating a scratch org to creating a simple Apex class or LWC to deploying your code to a sandbox.

## Common Salesforce CLI Commands

Here are common CLI commands that you'll use the most:

- `sf org login web`: Authorize an org
- `sf org open`: Open your org in a browser
- `sf org create scratch`: Create a scratch org
- `sf project deploy start`: Deploy metadata to your org
- `sf project retrieve start`: Retrieve metadata from your org
- `sf template generate <artifact>`: Scaffold new components, such as Apex classes and triggers, LWC components, Lightning apps, and more
- `sf apex <command>`: Run Apex tests, run anonymous Apex blocks, and view logs
- `sf data <command>`: Work with test data
- `sf alias <command>`: Manage org aliases
- `sf config <command>`: Configure CLI settings

## Use Agentforce Vibes to Build Lightning Apps

Transform your ideas into custom Lightning apps that extend CRM workflows directly in Lightning Experience. Through natural conversations with Agentforce Vibes, implement custom objects and fields, complex business logic, and dynamic UI components. See [Build a Lightning App Using Agentforce Vibes](https://developer.salesforce.com/docs/platform/einstein-for-devs/guide/lexapp-overview.html).

## Additional Resources

- [Agentforce Vibes Developer Guide](https://developer.salesforce.com/docs/platform/einstein-for-devs/guide/einstein-overview.html)
- [Salesforce CLI Installation Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_intro.htm)
- [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/)
- [Salesforce CLI Command Reference](https://developer.salesforce.com/docs/atlas.en-us.sfdx_cli_reference.meta/sfdx_cli_reference/)
- [Salesforce CLI Plugin Development Guide](https://developer.salesforce.com/docs/platform/salesforce-cli-plugin/guide/conceptual-overview.html)
- [Salesforce VS Code Extensions Documentation](https://developer.salesforce.com/tools/vscode/)

## Repository layout

| Path                              | What                                                                                                                                  |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `customers/{env}-{alias}/`        | One package directory per customer org: `main/default/` metadata, optional `CLAUDE.md` (customer rules) and `docs/<product>/` (notes) |
| `products/<product>/`             | Knowledge base per 360 product (InstantDocs, Call Anchor, SMS App, …). Start at [`products/README.md`](products/README.md)            |
| `.claude/skills/`                 | Claude Code skills for product workflows (e.g. `/instantdocs-onboarding`)                                                             |
| `critical-instructions/`          | Rules Claude Code follows in this repo (imported by `CLAUDE.md`)                                                                      |
| `backups/<customer>/`             | Org state saved before changes (flows, templates, CSV backups)                                                                        |
| `workspace/<customer>/<product>/` | Git-ignored scratch space: client files, raw org pulls, build intermediates                                                           |
| `scripts/`, `tools/org-guard/`    | Guarded deploy/retrieve scripts and the Org Guard extension                                                                           |
| `force-app/`                      | Intentionally empty default package directory                                                                                         |

## Repo sync (automatic)

Nobody has to remember to pull or push. `main` is the shared copy and always matches what is deployed.

| When                                                        | What happens                                                                                              | How                                                                                                    |
| ----------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Claude session starts                                       | Pulls origin/main, pushes your local commits, lists your uncommitted files and teammates' unpushed work   | `.claude/settings.json` SessionStart hook                                                              |
| You deploy                                                  | Refuses a stale copy, takes the customer's deploy lock, deploys, then commits + pushes the deployed paths | `node scripts/sync/deploy.mjs <paths> [-- sf flags]` (also used by `scripts/deploy.ps1` and Org Guard) |
| You keep a retrieve                                         | Commits exactly those paths and pushes                                                                    | `node scripts/sync/repo-sync.mjs publish <paths> -m "retrieve(<customer>): …"`                         |
| End of every Claude turn                                    | Snapshots uncommitted work to `wip/<you>` without touching your files                                     | Stop hook (`repo-sync.mjs backup`)                                                                     |
| Claude runs a raw `sf project deploy start` or a force-push | Blocked; production deploys ask you first                                                                 | PreToolUse hook                                                                                        |

If a pull would overwrite a file you have edited locally, sync stops and changes nothing. Commit your change, run `git pull --rebase` and resolve the conflict, or ask Claude to.

Useful commands: `node scripts/sync/repo-sync.mjs status` (what is local-only, who is working where), `pull`, `locks`, and `unlock <customer>` (clears a stale lock; locks expire after 45 minutes anyway). `pause` / `enable` stop and resume the automatic hooks on one machine (deploys still sync).

Outside Claude, run `node scripts/sync/repo-sync.mjs pull` when you start work. Deploys through the scripts or Org Guard sync on their own.

## Per-customer folders (read this first)

Each customer has an independent package directory under `customers/`, mapped to its org in `customers/customers.json`:

Folders are named `{env}-{alias}`, where env is `dev`, `sandbox` or `prod`.

| Folder                              | Org alias                 |
| ----------------------------------- | ------------------------- |
| `customers/dev-utkarsh`             | Utkarsh - Dev             |
| `customers/dev-giftedson`           | Giftedson - Dev           |
| `customers/sandbox-elegant-altima`  | Elegant Altima - Sandbox  |
| `customers/sandbox-manish-minerals` | Manish Minerals - Sandbox |
| `customers/sandbox-rudra-motors`    | Rudra Motors - Sandbox    |
| `customers/sandbox-runwal`          | Runwal - Sandbox          |
| `customers/sandbox-wunderbar`       | Wunderbar - Sandbox       |
| `customers/prod-elephantine`        | Elephantine - Production  |
| `customers/prod-etha-realty`        | Etha Realty - Production  |
| `customers/prod-rudra-motors`       | Rudra Motors - Production |

**New orgs register themselves.** With VS Code open, Org Guard watches `~/.sfdx`; when an org is authorized (`sf org login web -a "Acme - Sandbox"` or **SFDX: Authorize an Org**), it creates `customers/sandbox-acme/main/default`, maps it in `customers/customers.json` and adds it to `sfdx-project.json`. If the folder name is taken it uses `sandbox-acme_1`, `sandbox-acme_2`, …. Re-authorizing an org that is already mapped creates nothing. Turn off with the `orgGuard.autoRegisterNewOrgs` setting.

`force-app/` is intentionally empty: it is the default package directory, so anything the CLI/Org Browser retrieves that does not exist locally yet lands there. With VS Code open, Org Guard automatically moves it into `customers/<customer>/` for the current default org (setting `orgGuard.autoSortRetrieves`). Files that already exist in the customer folder are left in `force-app` for you to compare; retrieves from unmapped orgs stay in `force-app`.

**VS Code:** right-click a file/folder → **Org Guard: Deploy / Retrieve This Source**. It blocks the action if the folder does not belong to the current default org, and asks for explicit confirmation when it does. The status bar shows `customer → org`; click it to switch. Install/update with `antigravity-ide --install-extension tools/org-guard/org-guard.vsix --force` (Antigravity IDE) or `code --install-extension ...` (VS Code) — install it in whichever editor has the Salesforce extensions. The built-in **SFDX: Deploy/Retrieve This Source** menus are NOT guarded — avoid them.

**Authorizing a client org without credentials** (Subscriber Access, single/one-time login URL):

```bash
node scripts/auth/connect.mjs "<login URL>"            # single login URL / frontdoor link / my-domain URL
node scripts/auth/connect.mjs                          # Subscriber Access: log in to the partner org in the opened
                                                       # browser, click Login on the subscriber
node scripts/auth/connect.mjs --refresh "Acme - Production" --keepalive   # session expired: log in again, then re-capture
```

It opens a dedicated Chrome profile (`~/.sf-auth-browser`) and reads the API session cookie itself. Then it tries to upgrade to a normal OAuth login with a refresh token, which keeps working after the browser session ends. Login-as and Subscriber Access sessions can't approve OAuth. For those it saves the session instead, which lasts only as long as the browser session; `--keepalive` stops it from timing out while you work. The new alias is picked up by Org Guard like any other login. `scripts/auth/login-sid.sh` is the manual fallback: you paste the cookie yourself.

**CLI:**

```powershell
.\scripts\use-customer.ps1 sandbox-rudra-motors              # switch default org
.\scripts\deploy.ps1   customers\sandbox-rudra-motors         # guarded deploy (syncs, locks, commits + pushes)
.\scripts\retrieve.ps1 customers\sandbox-rudra-motors         # guarded retrieve (existing files)
.\scripts\retrieve-new.ps1 sandbox-rudra-motors "ApexClass:RM_Foo" # pull new components into the folder
```
