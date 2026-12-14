---
description: Provision a Drupal DDEV environment for the target major (10, 11 or 12) for porting a module/theme - start DDEV, install the contrib (+ Selenium) add-ons, install the Composer dev toolchain (drupal-rector, PHPStan + extensions, coder, drush 13, drupal/core-dev for PHPUnit), and write rector.php / phpstan.neon / phpcs.xml.dist / testing web_environment from templates. Idempotent. Use for "/drupilot-setup", "set up the environment", "spin up DDEV for this module".
argument-hint: "[subject-path] [--php X.Y] [--target N|N.M]"
arguments: [subject]
allowed-tools: Bash, Read, Skill, Task, AskUserQuestion
---

# drupilot — setup (DDEV environment + dev toolchain)

You provision the full Drupal environment so the user never has to assemble a manual
LAMP stack. **English only.** Everything here is **idempotent**: detect-and-skip work
that is already done, and report state instead of redoing it.

## Step 1 — Gate: setup requirements

This step touches Docker, so gate the `setup` profile first. If a hard requirement is
missing, the script prints an actionable report and exits non-zero — in that case
**stop with no side effects** and tell the user to run `/drupilot-doctor`:

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/preflight.sh" --profile setup && bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; copy_legacy_state_once'`

**The upgrade plan.** Every version this command needs (target major, test-bed
core, declared range, PHP floor and target, Rector sets, names) comes from it,
never from the examples in this text (AR-26):

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/drupilot.sh" plan show --subject "$subject" 2>/dev/null || true`

If no "drupilot plan" block appears above, run: bash "${CLAUDE_PLUGIN_ROOT}/scripts/drupilot.sh" plan show

If that command exited non-zero (missing Docker/daemon/DDEV), do not proceed: show the
report and recommend `/drupilot-doctor`.

## Step 2 — Resolve subject, target major and PHP target

Determine the subject directory (`$subject` if it is a Drupal extension, else detect from the
cwd), its type (module/theme), the target major and the effective PHP target (the
target's own default unless one is set; `target_set` / `php_set` say whether a value
was set in the environment or `.drupilot.json`):

!`bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; SUBJ="${1:-$PWD}"; [[ -d "$SUBJ" ]] || SUBJ="$PWD"; T="$(subject_target_major "$SUBJ")"; P="$(resolve_php_target_for "$T")"; printf "subject_dir=%s\n" "$SUBJ"; printf "machine_name=%s\n" "$(subject_machine_name "$SUBJ" 2>/dev/null || echo -)"; printf "subject_type=%s\n" "$(subject_type "$SUBJ" 2>/dev/null || echo -)"; printf "target_major=%s\n" "$T"; printf "target_set=%s\n" "$([[ -n "$(config_get_explicit DRUPILOT_TARGET_MAJOR)" ]] && echo yes || echo no)"; printf "suggested_target=%s\n" "$(suggest_target_major "$SUBJ")"; printf "target_statuses=%s\n" "$(target_statuses)"; printf "allow_prerelease=%s\n" "$(config_bool DRUPILOT_ALLOW_PRERELEASE 0 && echo true || echo false)"; printf "php_target=%s\n" "$P"; printf "php_set=%s\n" "$([[ -n "$(config_get_explicit DRUPILOT_PHP_TARGET)" ]] && echo yes || echo no)"; printf "php_unconfirmed=%s\n" "$(php_target_unconfirmed "$P" && echo yes || echo no)"; printf "drupal_target=%s\n" "$(resolve_drupal_target)"; R="$(find_drupal_root "$SUBJ" 2>/dev/null || true)"; printf "site_core=%s\n" "$(drupal_core_version "${R:-/nonexistent}" 2>/dev/null || true)"; printf "newest_minors=%s\n" "$(for m in $(target_statuses | sed "s/:[a-z-]*//g"); do printf "%s " "$(target_released_minor "$m")"; done)"' _ "$subject"`

Nothing is persisted in this step until the draft upgrade plan below resolves
(D30). A `--target N` / `--php X.Y` flag in `$ARGUMENTS` wins over every other
source.

**Decision point — the target major (T-M3-15).** The Drupal major the port
targets (T) decides the test-bed, the toolchain cell and the PHP choices, so it
comes first. A pre-answer comes first, also in an autonomous run:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key TARGET_MAJOR --subject "<subject_dir>" --json
```

When its `value` is not null it is the answer (no tab; if `env_override` lists
`DRUPILOT_TARGET_MAJOR`, the environment variable wins). Otherwise, when
`target_set` is `yes`, when the developer's own words name the target ("to Drupal
12": the same as `--target 12`; "to 11.5" or "to the latest 11.x": `--target
11.5`, the newest of that major in `newest_minors`), or when the run is
autonomous, use that one (`target_major` in the first and the last case) with no
tab and say so in one line.
Else ask with **AskUserQuestion** (header "Target major"): `suggested_target` first
and marked recommended, then the others of `target_statuses` that are not below the
Drupal the code is already on (its `core_version_requirement`):

- **Drupal 12**: the newest major (PHP 8.5) and the default. The port keeps Drupal
  11.4 and later too (`^11.4 || ^12`) while the code allows it.
- **Drupal 11**: supported until December 2028. From Drupal 8, 9 or 10 it is an
  upgrade; for a module already on Drupal 11 it is an **update to the newest 11.x**
  (11.4 to 11.5): label the option that way. It is suggested first for a module
  inside a Drupal 11 site that does not admit Drupal 11 yet.
- **Drupal 10**: end of life, no more security releases. Only for a site that
  cannot move further yet; say so.

Any step up is one port, whatever the majors in between: Drupal 9 goes to 10, 11 or
12 directly.

Use the answer as T below: T is always the major. A named minor (`11.5`) is passed
as it is only to `--target` of `resolve-workspace.sh` and `upgrade-path.sh`; the
test-bed runs the newest minor of T in any case.

**An update inside one major, in a site on an older minor.** When `site_core` is a
minor of T older than T's in `newest_minors`, and no minor was named, the port can
run in the site but is then only tested on the site's own minor. In a guided run
ask with **AskUserQuestion** (header "Where to test"): *A test-bed on the newest
minor (recommended)*: go on as if `--target <newest minor>` was given (and, as for a
site on an older major, with `DRUPILOT_WORKSPACE_DIR` outside the site), or *In this
site, on `<site_core>`*. In an autonomous run stay in the site and say it in one
line. drupilot never updates the site's core.

**Decision point — the pre-release opt-in (T-M6-07, CC-15).** Read T's status
from the version data:

```bash
bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; target_get "${1}" .status' _ <T>
```

When it is `supported` or `eol`, go on: there is nothing to opt into. When it is
`pre-release` (a major with no stable release yet) and `allow_prerelease` is not
`true`, the plan below would
refuse T (`prerelease-not-opted-in`). A pre-answer comes first:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key ALLOW_PRERELEASE --subject "<subject_dir>" --json
```

When its `value` is `yes`, opt in with no tab; when it is `no`, take the newest
`supported` major of `target_statuses` as T and say so in one line. Otherwise ask with **AskUserQuestion** (header
"Pre-release", default = the recommended option):

- **No — port to the newest supported major (recommended)**: T becomes that one.
- **Yes — port to Drupal T as a preview**: its core is a pre-release; drupilot plans
  the port and reports what the pre-release removes from core.

Never ask it in an autonomous run: resolve the plan as it stands there, and its
`prerelease-not-opted-in` refusal stops the run with nothing written. After an
opt-in, pass `DRUPILOT_ALLOW_PRERELEASE=true` to the plan below with the answered
values.

**Decision point — let the developer pick the PHP target (G4/G5).** The PHP
version pins the whole toolchain (PHPStan, PHPCS, DDEV `php_version`, and the
ceiling of Rector's PHP floor). When T is not 11, use the target's own default
(`php_target` above, recomputed for T if the target changed: `config/targets/<T>.json`
`php_defaults.tab`) with no tab. For Drupal 11 make it an explicit choice with
**AskUserQuestion** (header "PHP target", default = the recommended option)
*unless* `php_set` is `yes` (a pinned value) or the run is autonomous. A
pre-answer comes first:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key PHP_TARGET --subject "<subject_dir>" --json
```

When its `value` is not null, it is the answer: no tab, and say so in one line. If
`env_override` lists `DRUPILOT_PHP_TARGET`, the environment variable wins: say so and
keep it. A pre-answered `8.5` still gets the Drupal 11.3 warning below. When `value`
is null (unset, or invalid — already warned), continue as above. Offer:

- **8.4 — recommended** (`php_support.recommended`) — current, supported on
  Drupal 11; the default.
- **8.3 — safe floor** (`DRUPILOT_PHP_TARGET` default) — conservative; supported
  on every Drupal 11 branch.
- **8.5 — needs Drupal 11.3+** — Drupal supports it from 11.3 on (not on 11.2 or
  earlier) and no Rector `php85` set is assumed (Rector uses `php84`); if chosen,
  say so, and relay `ddev-up.sh`'s warning when the core is older.

Never proceed on 8.5 without that note.

**Resolve and freeze the draft upgrade plan (AR-06, ADR 0018).** Every later
stage reads its versions from this plan. Find the Drupal root first with the
read-only workspace resolver (Step 3 explains its fields; for a loose subject
the root is the test-bed it will create):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/resolve-workspace.sh" --subject "<subject_dir>" --target <T> --json
```

(`--target 11.5` when a minor was named.) When `.in_place_ok` is `false` (a site on an
older major than T, or on an older minor than the one named: a Drupal 11 site for
Drupal 12, an 11.4 site for 11.5), settle the workspace
first as Step 3 describes (a test-bed through `DRUPILOT_WORKSPACE_DIR`) and run the
resolver again: never freeze a plan under such a site, and never upgrade its core. Then resolve the draft
plan. Pass `DRUPILOT_TARGET_MAJOR` / `DRUPILOT_PHP_TARGET` only for a value that was
answered in a tab, pre-answered or given as a flag (a pinned or default value is read
by the script itself); add `--auto` in an autonomous run:

```bash
DRUPILOT_TARGET_MAJOR=<T> DRUPILOT_PHP_TARGET=<X.Y> bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/upgrade-path.sh" --subject "<subject_dir>" --phase draft --root "<drupal_root>" --freeze --json
```

- **Exit 0**: the plan is frozen in the root's lock. Report in one line the
  target and its test-bed core (`target.bed_core`), the declared range
  (`range.constraint`), the PHP window (`php.floor`..`php.final`) and the hops.
  When `core_removals` is not empty, list what the target removes from core that
  the subject still uses (each `name`, `detector` and `files`), and name the
  `hard_breaks` a person must resolve (a removed base theme, a removal with no
  replacement); a removed module with a contrib replacement is checked against
  drupal.org's release feed in the assessment (ADR 0031). A `null`
  `core_removals` means the plan was frozen before drupilot computed them
  (1.0.0-alpha.5 or earlier): for the list, run
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/scan-removals.sh" --subject "<subject_dir>" --offline --json`
  and read its `core_removals` and `hard_breaks` the same way.
  - When `.target.preview` is `true` (a pre-release major), say so
    once: the port is a preview on the pre-release core `target.bed_core`, and its
    core removals above are the Drupal T readiness report.
  - Persist the answered values (`prefs_set DRUPILOT_TARGET_MAJOR <T>`,
    `prefs_set DRUPILOT_PHP_TARGET <X.Y>`, and `prefs_set
    DRUPILOT_ALLOW_PRERELEASE true` after a pre-release opt-in; run with
    `DRUPILOT_PROJECT_DIR=<drupal_root>`): now when `drupal_root_exists` is `true`,
    else right after 3a creates the root, before the subject is placed.
- **Exit 2 with `.code` `d7-auto`**: stop with its `.message`; nothing was written.
- **Any other exit 2**: nothing was written or persisted. Show `.message` and
  offer the refusal's `.choices` (each names the tab to re-ask in `.tab` or the
  values to `set`). Then ask the target and PHP tabs again, this time even when a
  pre-answer, a flag or a pinned value decided them (that value led to the
  refusal), and resolve again with the new answers. In an autonomous run, stop
  with the message instead.
- **Exit 1**: a usage error; show it and stop.

The plan is resolved once more at the end of 3c, when the test-bed's core is
installed and recorded in the lock (see there).

## Step 3 — State the plan, then do the work via the ddev-environment skill

Before acting, state in English what you will do: create/start the DDEV project of
the target major (Drupal T), install add-ons, install the Composer dev toolchain, place/symlink the subject
under `web/modules/custom` or `web/themes/custom`, and write the tool configs. Note that
the heavy steps (composer create-project/require, add-on installs) take a while.

Use the **ddev-environment** skill for the operating procedure and gotchas, then run the
leaf scripts in order. Each is idempotent.

**Subject placement (important).** drupilot uses the `recommended-project` layout: Drupal
lives at the project root and the subject lives under `web/modules/custom/<machine_name>`
(or `web/themes/custom/...`). A LOOSE checkout (a module/theme that is NOT already inside a
Drupal site) is never scaffolded on top of — that would intermix the module with Drupal's
own `composer.json`/`web/`/`vendor/`. Two scripts handle placement: resolve the workspace
first, then place the subject AFTER 3a creates Drupal (`composer create-project` needs an empty
root). Run the read-only resolver to decide WHERE:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/resolve-workspace.sh" --subject "<subject_dir>" --target <T> --json
```

It emits `{subject_src, machine_name, type, loose, drupal_root, drupal_root_exists,
subject_dest_rel, subject_dest_abs, placement, already_placed}`. For a loose subject it
targets a sibling Drupal root `<parent>/<machine_name>-d<T>` (`-d11` for Drupal 11, or `DRUPILOT_WORKSPACE_DIR`),
keeping the original checkout pristine; for a module already inside a Drupal root it reports
`loose:false` and the existing layout is kept (full back-compat). `ddev-up.sh` consults this
resolver internally, so the loose subject is never scaffolded on top of.

`.layout` says why: `in-place` (inside a Drupal root with core installed — when
`.in_place_ok` is false the site runs an older major than T, or an older minor than the one
named (`.core_version`): tell the developer an in-place port needs the site on it first, and offer a test-bed by setting
`DRUPILOT_WORKSPACE_DIR` outside the site), `project-no-core` (a module of a Composer project
checkout whose core is not installed, e.g. a monorepo clone: the test-bed is
`<parent>/<project>-d<T>`, next to the repository), `repo-subdir` (a sub-directory of a git
repository that is not a Drupal project: `<parent of the repository>/<machine_name>-d<T>`) or
`standalone`. A test-bed is never created inside the developer's repository
(`testbed_inside_origin:true` only with an explicit workspace there — warn). For
`project-no-core` and `repo-subdir` the resolver's `placement` is always `copy` (a move would
delete the module from its repository): skip the layout tab below and say so; the copy gets
a git baseline so its local patch holds only the port (plus a patch relative to the
repository root).

**Decision point — workspace layout for a loose checkout.** When `loose:true` and
`.layout` is `standalone`, make the
placement an explicit choice with **AskUserQuestion** (header "Workspace layout", default =
the recommended option) *unless* the run is autonomous (an autonomous run shows no tab and
resolves with the `move` default). Offer:

- **Sibling dir + move — recommended** (`DRUPILOT_PLACEMENT=move`) — relocate the checkout
  into `<machine_name>-d<T>/web/.../custom/<machine_name>`; it stays a git repo, just at a
  new path; the default.
- **Sibling dir + symlink** (`DRUPILOT_PLACEMENT=symlink`) — keep editing your original path
  and symlink it into the test-bed. Gate on `autonomous=false`.
- **Sibling dir + copy** (`DRUPILOT_PLACEMENT=copy`) — duplicate the checkout into the
  test-bed; the original is untouched. Gate on `autonomous=false`.

Persist the answer with `prefs_set DRUPILOT_PLACEMENT <mode>` so place-subject.sh reuses it.
Before the tab, check for a pre-answer, which also applies to an autonomous run:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key PLACEMENT --subject "<subject_dir>" --json`.
When its `value` is not null (`move` / `symlink` / `copy`), skip the tab, prefix
`place-subject.sh` with `DRUPILOT_PLACEMENT=<value>` (it persists the placement
itself) and say so in one line; when it is null, ask.

Then, AFTER 3a has created Drupal, place the subject (idempotent — detect-and-skip when
already placed). Pass `--yes` because the workspace tab above already captured consent for
the relocating `move` (so the script does not re-prompt), and prefix
`DRUPILOT_TARGET_MAJOR=<T>`, so it resolves the same test-bed:

```bash
DRUPILOT_TARGET_MAJOR=<T> bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/place-subject.sh" --subject "<subject_dir>" --yes
```

It places the loose subject into `<root>/web/{modules,themes,profiles}/custom/<machine_name>`,
persists `DRUPILOT_WORKSPACE_DIR` + `DRUPILOT_PLACEMENT` to `.drupilot.json`, and runs
`ensure-gitignore.sh` on the new root. Exit code 2 means the Drupal root does not exist yet
(run 3a first); a non-loose subject is a no-op. Before placing it records the origin's
`git status` baseline (`origin-hygiene.sh --snapshot`); a `copy` skips local-environment
residue (`.ddev/`, `vendor/`, `.drupilot*`, `.phpstan-cache/`, `node_modules/`) and drops
symlinks escaping the checkout. If the resolver JSON lists `residue` or `residual_ddev:true`,
tell the developer (report-only — never delete anything in their checkout).

For a subject that is **already inside** a Drupal root (`loose:false`), record the origin
baseline yourself (idempotent — an existing baseline is kept), substituting `<subject_dir>`:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/origin-hygiene.sh" --snapshot --subject "<subject_dir>" --placement in-place
```

### 3a — Bring up the DDEV project

Run this yourself via the Bash tool, substituting `<subject_dir>` with the resolved
subject directory from Step 2's context and `<ddev_name>` with the DDEV project name (do not
run it verbatim). Pass `--name` explicitly: without it the project is named after the
test-bed directory (e.g. `my_module-d11` → `my-module-d11`). A good default is the
`machine_name` from the resolver plus `-d<T>` (`-d11` for Drupal 11); the script sanitizes
it to a hostname-safe value. Prefix `DRUPILOT_TARGET_MAJOR=<T>` (as for
the resolver), and pass no `--php`: the script takes an explicit `DRUPILOT_PHP_TARGET`,
else the frozen draft plan's `php.final`:

```bash
DRUPILOT_TARGET_MAJOR=<T> bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/ddev-up.sh" --subject "<subject_dir>" --name "<ddev_name>" --docroot web
```

All logs, the preflight report and the ddev/composer output go to stderr; add `--json` for
a `{project_dir, project_name, php_version, primary_url, drupal_target}` summary on stdout.

This configures the target's DDEV project type (`target_ddev_type`) with `--docroot=web` and
an explicit `DRUPILOT_PHP_TARGET` (the environment or the root's `.drupilot.json`), else
the PHP of the frozen plan (`php.final`), else the target's default, starts DDEV, runs `ddev composer create-project drupal/recommended-project:^11`
(`create` on DDEV < 1.24.2; for a pre-release major, the plan's pre-release core) when there is
no composer.json, ensures `drush:^13` (none where the toolchain cell has no drush), and reads
the generated `.ddev/config.yaml` rather than assuming hostnames/images. It refuses (exit 1,
nothing changed) a root whose installed core is an older major than T. It skips if the project is already configured/running.
A root whose `vendor/` is missing (e.g. after `/drupilot-clean`) gets `ddev composer
install`; an empty root may be filled from the cached base core (`DRUPILOT_CORE_CACHE`)
and, in deterministic mode, is created with the core version the lockfile froze. Its
`--json` says which: `core_source` = create | cache | existing | install.

### 3b — Install the add-ons

Run this yourself via the Bash tool once 3a has the project up, substituting
`<drupal_root>` with the `drupal_root` from the resolve-workspace.sh JSON (the
working directory may be the original checkout, which is not the DDEV project,
or may no longer exist after a `move`):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/ddev-add-ons.sh" --contrib --dir "<drupal_root>"
```

Add `--selenium` only when the subject has FunctionalJavascript tests (a
`tests/src/FunctionalJavascript/` directory in it or in a submodule). Without
them leaving Selenium out is the flow, not a deviation: do not log it.

Installs `ddev/ddev-drupal-contrib` and, with `--selenium`, `ddev/ddev-selenium-standalone-chrome`
(v2), then restarts. It detects already-installed add-ons and soft-warns (does not fail)
if Selenium cannot install — note that FunctionalJavascript tests will be skipped in
that case.

### 3c — Install the Composer dev toolchain

Do NOT hand-write `ddev composer require --dev ...`: the toolchain is installed by a
deterministic script that pins the versions, proves the result works and freezes it
in the lock. Run it yourself via the Bash tool once 3a/3b are done, substituting
`<drupal_root>` with the `drupal_root` from the resolve-workspace.sh JSON (do not run
it verbatim — the script rejects an unsubstituted placeholder):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-toolchain.sh" --dir "<drupal_root>" --json
```

Add `--with-upgrade-status` to also install `drupal/upgrade_status` (skipped, with a
note, on a Drupal 12 bed: no drush); `--dry-run` prints the resolved package specs
without running Composer.

It installs drupal-rector, `rector/rector`, PHPStan + extension-installer +
phpstan-drupal + phpstan-deprecation-rules, drupal/coder (`DRUPILOT_CODER_CONSTRAINT`)
and **`drupal/core-dev`** (PHPUnit + the Drupal test dependencies, matched to the
installed core by `core_dev_requirement` — without it `/drupilot-test` cannot run a
single test). Versions come from, in order (`DRUPILOT_TOOLCHAIN_SOURCE=auto`): the
project lock when it pins the whole known-good set, otherwise the shipped
**known-good reference** `config/toolchain-reference.json`; with
`DRUPILOT_DETERMINISTIC=false`, the `.packages` ranges. Then it runs a **smoke test**
(a Rector dry-run with the Drupal 10 set + `phpstan --version`) and re-syncs the lock
(`lock-sync.sh`), so `rector/rector`, `drupal/core-dev` and the rest are frozen. It
is idempotent: when everything is already installed at its pinned version, Composer
is not run.

Read the JSON (`ok`, `status`, `source`, `smoke`) and act on the exit code:

- `0` — installed (or `unchanged`) and the smoke test passed.
- `3` — **the toolchain is installed but broken** (`status: "smoke-failed"`; e.g.
  `[ERROR] Could not detect twig set.` from an incompatible `rector/rector`). Show
  the diagnostic from stderr (installed vs known-good versions) and do NOT continue
  to assess/port on it. The fix is the known-good set:
  `install-toolchain.sh --dir "<drupal_root>" --source reference` (it refreshes the
  lock). Never work around a crash by reading Rector's output as "no changes".
- `2` — a requirement is missing or DDEV is not running (fix 3a first).
- `1` — Composer could not resolve the set (its output is on stderr); if the pinned
  set did not resolve it already retried once with the ranges (`fallback_to_ranges`).

Once the toolchain is installed (exit 0), the lock records the test-bed's real
core: run the Step 2 draft command again (`upgrade-path.sh ... --phase draft --root
"<drupal_root>" --freeze --json`, with the same variables). When the installed core is
another minor than the one the draft named (an existing site, a cached core, a newer
release), it re-plans on the installed core and refreezes; otherwise it reuses the
frozen draft. A refusal now (exit 2) stops the setup with its message and choices.

drupal/coder ships a Composer plugin (`*/phpcodesniffer-composer-installer`) that
auto-registers the PHPCS `installed_paths`. Allow that plugin, let it run, then just
verify with `ddev exec vendor/bin/phpcs -i` (it must list `Drupal` and `DrupalPractice`).
If you set `installed_paths` MANUALLY, register all THREE paths coder's Drupal standard
references — `coder_sniffer`, `phpcs-variable-analysis` and `slevomat/coding-standard` —
not just `coder_sniffer`, or phpcs aborts with "Referenced sniff ... does not exist":
`ddev exec vendor/bin/phpcs --config-set installed_paths vendor/drupal/coder/coder_sniffer,vendor/sirbrillig/phpcs-variable-analysis,vendor/slevomat/coding-standard`

### 3d — Install the subject's own requirements

The test-bed is a fresh project with the subject placed in it, so the libraries and
contrib modules the subject's `composer.json` requires (`require`, minus PHP, extensions
and core) are not installed yet: PHPStan would report their classes as not found and the
tests could not enable the module. Its test requirements too (`require-dev` without the
toolchain, and the `test_dependencies` of its `info.yml`, installed with `--dev`, `dev: true`
in the JSON), or its tests fail in `setUp()` with "missing modules". Install them, substituting `<subject_path>` with the
placed subject:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-subject-deps.sh" --subject "<subject_path>" --json
```

Exit 0: installed, already present, nothing required, or `report-only` (your own project:
its `composer.json` is left alone; tell the developer which packages are missing). Exit 3:
a requirement cannot be installed (`failed[]` names it and Composer's reason, e.g. a
contrib module with no release for the bed's core): report it as an external blocker of
the port. To try a contrib module whose core constraint does not admit the bed yet, set
`DRUPILOT_LENIENT_DEPS=drupal/<project>` and rerun `install-toolchain.sh --dir <drupal_root>`
(it installs composer-drupal-lenient and writes its allowed-list;
`install-subject-deps.sh` does not read the variable), then rerun
`install-subject-deps.sh`; never edit the subject's `composer.json` to make
it install.

## Step 4 — Write the tool configs from templates

Render the config templates with the deterministic renderer — do NOT substitute the
`{{PLACEHOLDER}}` tokens by hand. Run it yourself via the Bash tool, substituting
`<drupal_root>` with the `drupal_root` from the resolve-workspace.sh JSON and
`<machine_name>` / `<modules|themes|profiles>` with the placed subject's in-tree path
(do not run it verbatim — the script rejects an unsubstituted placeholder):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/render-templates.sh" --root "<drupal_root>" \
  --subject-path "web/<modules|themes|profiles>/custom/<machine_name>" --json
```

It renders, validates and writes, at the Drupal root:

- `templates/rector.php.tmpl` -> `rector.php` (checked with `php -l`), at the PHP
  floor of the core range `core-strategy.sh` recommends (`php_floor` in the JSON)
- `templates/rector-compat.php.tmpl` -> `rector-compat.php` (checked with
  `php -l`) when the compat pass has a rule to run (the plan's
  `rector.compat_rules`, checked against the installed Rector's rule audit,
  ADR 0030); otherwise its entry is `skipped`
- `templates/phpstan.neon.tmpl` -> `phpstan.neon`
- `templates/phpcs.xml.dist.tmpl` -> `phpcs.xml.dist` (checked with `xmllint --noout`,
  or `phpcs --standard=<file> -e` when xmllint is absent)
- `templates/ddev-web-environment.yaml.tmpl` -> a SEPARATE `.ddev/config.testing.yaml`
  (never merged into the generated `config.yaml`). ddev-drupal-contrib already provides
  `SIMPLETEST_DB`, `SIMPLETEST_BASE_URL=http://web`, `BROWSERTEST_*` and `DTT_*` in its
  `config.contrib.yaml`, and the Selenium add-on provides `MINK_DRIVER_ARGS_WEBDRIVER`
  (with `"w3c":true`) in its own config; this file only adds `SYMFONY_DEPRECATIONS_HELPER`
  and `DRUPAL_DEPRECATION_FILTER_CONFIG`, so it merges cleanly instead of clobbering them. It must NOT re-declare
  `MINK_DRIVER_ARGS_WEBDRIVER`: it loads after the add-on's file and would replace its
  working value (Drupal 11.4 forces `w3c` to false when the value omits it, and the
  Selenium image then refuses every FunctionalJavascript session). An older generated
  copy is upgraded automatically; run `ddev restart` when `restart_needed` is true.

Token values come from the resolved config: `{{PHP_TARGET}}` (`resolve_php_target`),
`{{PHP_FLOOR}}`/`{{PHP_FLOOR_ID}}`/`{{PHP_FLOOR_SET}}` (the Rector PHP floor, e.g.
`8.1`/`PHP_81`/`php81` for `^10 || ^11`), `{{PHP_SET}}` (no current template uses it),
`{{DRUPAL_TARGET}}`, `{{PHPSTAN_LEVEL}}` (`DRUPILOT_PHPSTAN_LEVEL`) and `{{SUBJECT_PATH}}`
(`{{WEBDRIVER_HOST}}` is still resolved and accepted by `--set`, but no current template
uses it). Override one
with `--set KEY=VALUE` only if it is genuinely wrong. Use `--dry-run` to preview.

Read the JSON (`files[].status`, `ok`, `restart_needed`) and act on it:

- `written` / `unchanged` — done. If `restart_needed` is true, run `ddev restart`.
- `upgraded` — the file was generated by an OLDER drupilot template (e.g. a pre-0.9.0
  `phpstan.neon` with the deprecated `drupal_root`, or the invalid pre-0.9.0
  `phpcs.xml.dist`), or it is an untouched `rector.php`/`rector-compat.php` render
  for another PHP floor or another subject of a shared test-bed; it was backed up
  under `<drupal_root>/.drupilot/backups/` and regenerated without asking, also in
  an autonomous run. Report the backup path.
- `differs` (exit 3) — the file exists, carries the current template generation and is
  not what the template renders, i.e. it was hand-edited. The unified diff is on
  stderr. Do not overwrite a config the user has hand-edited without saying so: show the
  diff and ask (`AskUserQuestion`: replace / keep), unless
  `choice.sh --key CONFIG_CONFLICT --subject "<subject_dir>" --json` returns a `value` (`keep` / `replace`):
  then apply it without asking and say so. On "replace", re-run with
  `--only <name> --force` (the old copy is backed up under `<drupal_root>/.drupilot/backups/`).
  An autonomous run keeps the existing file and reports it.
- `invalid` (exit 3) — the rendered file failed validation and was NOT written; report the
  validator output from stderr. Never hand-write the file to work around it.

Then ensure drupilot's generated artifacts are git-ignored at the Drupal root, so a
coverage run or the `.drupilot.json` preference file can never leak into a contribution
patch. This MERGES a marker-delimited block into any existing `.gitignore` (it never
overwrites the project's own ignores) and is idempotent. Run this yourself via the Bash
tool, substituting `<drupal_root>` with the `drupal_root` from the resolve-workspace.sh
JSON (do not run it verbatim — the script rejects an unsubstituted placeholder):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/ensure-gitignore.sh" --root "<drupal_root>"
```

Equivalently, `--subject "<subject_dir>"` derives the root itself (the enclosing Drupal
root, or the test-bed root for a loose subject).

## Step 5 — Report

Once the environment is up and the subject is placed, record the **setup** stage
in the subject's `state.json` (the per-module registry; it also snapshots the
frozen toolchain from the lock). Run it yourself with the subject's final path
(the placed `web/<modules|themes|profiles>/custom/<name>` for a loose subject):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/state.sh" record --subject <placed_subject_path> --stage setup
```

Then print the final state: DDEV project name and status, PHP target (for 8.5, note
that it needs Drupal 11.3 or later), which add-ons are installed, the toolchain versions, and which config files
were written or left untouched. Recommend the next step: `/drupilot-assess`.

Run the long steps in the foreground with their time limits, and report progress: a
headless `claude -p` run stops a background job when the session ends. If you delegate
the whole environment build, use the Task tool with the **drupal-port-orchestrator**
subagent, in the foreground, but for a plain setup the scripts above are enough.
