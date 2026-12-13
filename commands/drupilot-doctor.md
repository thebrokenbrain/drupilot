---
description: Verify all drupilot software requirements (git, jq, php/composer, Docker + daemon, DDEV, SSH/PAT for contribution) grouped by what each is for, plus report-only health checks for known pitfalls (generated configs, toolchain vs known-good, disk space, origin residue), with per-platform install instructions, then OPTIONALLY run assisted installation after explicit confirmation. Use for "/drupilot-doctor", "check my setup", "what do I need to install", or when a command reports a missing hard requirement.
argument-hint: "[install]"
arguments: [action]
allowed-tools: Bash, Read, Skill, AskUserQuestion
---

# drupilot — doctor (requirements check + assisted install)

You verify the developer's environment and, only with explicit confirmation, help
install what is missing. **English only** in all output.

## Step 1 — Run the full readiness report

Run preflight with the `all` profile so it reports every requirement without gating any
single operation (profile `all` always exits 0; it is report-only). `--deep` probes the
real PHP inside DDEV (one `ddev exec` call) when the container is up — the full report can
afford it; the per-command gate and the SessionStart hook deliberately do not pass it.
`--extended` adds the **health** checks for known pitfalls (report-only, never part of
`ready`): xmllint, the sed flavour, a well-formed `phpcs.xml.dist` and a `phpstan.neon`
without the deprecated `drupal_root` at the Drupal root, the installed dev toolchain vs
the known-good reference (from `composer.lock`, no PHP run), free disk space, and
drupilot/DDEV residue in the subject's origin checkout. The subject is the current
directory (this command's one argument is `install`, never a path):

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/preflight.sh" --profile all --deep --extended`

**The upgrade plan.** Every version this command needs (target major, test-bed
core, declared range, PHP floor and target, Rector sets, names) comes from it,
never from the examples in this text (AR-26):

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/drupilot.sh" plan show 2>/dev/null || true`

If no "drupilot plan" block appears above, run: bash "${CLAUDE_PLUGIN_ROOT}/scripts/drupilot.sh" plan show

Also capture the structured form to reason about precisely:

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/preflight.sh" --profile all --deep --extended --json`

## Step 2 — Render readiness

Present the result grouped by purpose, in English:

- **Analysis (assess / static port):** git, jq, and PHP-or-Composer.
- **Environment & tests (DDEV):** Docker, Docker daemon running, DDEV, Selenium add-on.
- **Contribution (Drupal.org):** git identity, SSH key or GitLab PAT, drupal.org
  account + GitLab ToS, optional glab/curl.
- **Health (known pitfalls)** — the rows with `category: "health"`: xmllint, sed
  flavour (info), generated configs, one row per toolchain package plus
  `toolchain_combo`, disk space, origin residue. They are warnings, never blockers:
  say so, and never fold them into the readiness summary.

For each check use the JSON `ok`/`present`/`kind` to mark it: satisfied (with the
detected version), optional-and-missing, or missing/insufficient (show required vs
found). End with the one-line readiness summary, e.g.
"Ready for: analysis yes - environment+tests no (missing Docker) - contribution
partial (no PAT)".

## Step 3 — Per missing item, show OS-specific install instructions

For every check that is not satisfied, surface its `hint` field from the JSON — it is
already OS-aware (the engine detected the OS). Detect the OS yourself only to phrase the
guidance:

!`bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; printf "os=%s\n" "$(os_id)"'`

On the user's Fedora, package installs use `sudo dnf install ...`; Docker and DDEV use
their official installers. For Docker, also state the post-install step (add the user to
the `docker` group and re-login) and that the daemon must be **started/running**, not
just installed. For SSH/PAT, point at the drupal.org URLs from the hints and never ask
for or print a token value.

**Toolchain vs known-good.** When the JSON's `toolchain.match` is false, show a small
table of `toolchain.installed` vs `toolchain.known_good` for the packages in
`toolchain.differs`. If `toolchain.known_broken` is non-empty, say plainly that the
installed combination is known to break (quote each `symptom`, e.g. "[ERROR] Could
not detect twig set.") and give the repair, which runs inside DDEV and never on the
host: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-toolchain.sh" --dir <toolchain.root>
--source reference` (it also refreshes the lock). A version that only differs, with
no known-broken match, may well work: report it as information. For an invalid
`phpcs.xml.dist` or a `phpstan.neon` with `drupal_root`, relay the row's hint
(`render-templates.sh ... --force`, which backs the old file up first). For origin
residue, relay the paths and the hint; never delete anything in the origin yourself.
For low disk space, point at `/drupilot-clean`.

## Step 4 — Offer assisted installation (opt-in only)

Assisted install only runs when the user clearly asks for it — either the first
argument (here: "$action") is `install`, or the user confirms after you offer. **Never install anything
without explicit confirmation.**

**Decision point — let the developer choose what to install (G4/G5).** When there
is at least one missing/insufficient *installable* tool (git, jq, php, composer,
docker, ddev — not the manual items like the drupal.org account or SSH key), use
**AskUserQuestion** to put them in control instead of a yes/no:

- A **multi-select** (header "Install") listing each missing installable tool as
  an option, pre-selected, so the developer can deselect any they want to handle
  themselves.
- Plus a single follow-up (header "How"): **Install selected** /
  **Show the commands first** (print the per-OS commands, install nothing) /
  **Skip** (leave it to the developer).

These tabs are never pre-answered (`DRUPILOT_CHOICE_DOCTOR_INSTALL` has no
effect): installing software always needs an explicit answer.

Then:

1. Confirm exactly which tools will be installed (only the selected
   missing/insufficient ones) and the command used per the detected OS.
2. Note the limitations: Docker needs a manual group-add + re-login (guided, not
   forced) and the daemon must then be started; package managers require sudo.

For the privileged steps the installer needs `sudo` without a TTY. On Linux, set this
up first with the global **sudo-askpass** skill (it auto-detects the desktop's askpass
helper and exports `SUDO_ASKPASS`), then call the installer **yourself via the Bash
tool** in the same shell so the variable is in scope. The command below is a template —
substitute the confirmed tool list for `<tools...>`; **do not** run it verbatim:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-deps.sh" <tools...>
```

where `<tools...>` is the explicit list the user confirmed (e.g. `git jq docker ddev`)
or `all`. The installer is idempotent: it skips tools that are already present and OK,
detects the OS via `os_id` (Fedora -> dnf), uses `sudo -A` when `SUDO_ASKPASS` is set,
and refuses to install anything without `--yes`/`DRUPILOT_ASSUME_YES` unless a TTY
confirmation is given.

## Step 5 — Re-check

After any install, re-run Step 1's report so the user sees the updated readiness, and
remind them of any manual follow-up (Docker group re-login, starting the daemon,
uploading the SSH key / exporting the PAT). If nothing was missing, simply confirm the
environment is ready and point at `/drupilot-setup` as the next step.
