---
description: Phase 1 minimal port of a module/theme to the target Drupal (10, 11 or 12) — apply official drupal-rector, then the version-filtered digests layer, then ad-hoc rules, plus the minimal manual changes (core_version_requirement etc.), and validate with phpcbf/phpcs/phpstan. Use when the user wants the subject to run on a newer Drupal with its original behavior intact, without architectural refactoring.
argument-hint: "[module-or-theme-path] [--php X.Y]"
arguments: [subject]
allowed-tools: Bash, Read, Write, Edit, Glob, Grep, Task, Skill, AskUserQuestion
---

# /drupilot-port — Phase 1: minimal compatibility port

> **T is the target major** of the port: 10, 11 or 12, the frozen plan's
> `target.major` (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/drupilot.sh" plan show`),
> with the range it declares. An example below that names Drupal 11 or
> `^10 || ^11` is the Drupal 11 one: read T and the plan's range in its place. A
> fact with its own version ("needs Drupal 11.3", "removed in 11.0") stays as
> written.

Goal: make the subject **work on the target Drupal while preserving its original
functionality**, with the *minimum* changes. This is **not** a refactor — no
architecture changes, no API modernization for its own sake. Anything beyond
mechanical compatibility is explicitly deferred to Phase 2 (`/drupilot-refactor`).

Subject path argument: the first argument of `$ARGUMENTS` that is neither a flag
nor a flag's value (`--php 8.4`), when it is a directory; else the current
working directory. The commands below are filled in with the first argument
("$subject"): when that is not the subject (`/drupilot-port --php 8.4 <path>`) or
is empty, put the subject's path in its place. A `--php X.Y` in `$ARGUMENTS` names the PHP target the port expects. The
setup froze it in the plan, and the port never changes it: once the Drupal root is
known, read the frozen value with
`bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; DRUPILOT_PROJECT_DIR=<drupal_root> plan_get .php.final'`.
If it differs from X.Y (or there is no frozen plan), stop before changing any file
and tell the developer to re-plan with `/drupilot-setup <path> --php X.Y`. If it
matches, go on as usual.

**Decision log — throughout the port.** The moment you revert or hand-edit a
change Rector made, ignore or override a script's verdict (port-safety,
classify, core matrix, a digests rule kept against its flag...), skip a step
this command prescribes, fix something validation or the tests caught after
the port, change a test's form, leave a pre-existing bug unfixed, or introduce
a behavior difference a reviewer must check, record WHAT and WHY:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/log-decision.sh" --subject <subject> \
  --kind <rector-revert|post-port-fix|script-divergence|skip|manual-override|tooling-deviation|test-adaptation|behavior-change|preexisting-bug> \
  --what "<what you did>" --why "<why>" [--rule <Rector rule>] [--file <path>] \
  [--script <script>] [--detected-by <tool>] [--review-hint "<how to review>"]
```

It appends to `<root>/.drupilot/decisions.jsonl` and regenerates `decisions.md`
beside it; the port report and the layer report merge the entries. A divergence
that is not logged is a defect: the report would show the tool's output as kept.

## Step 0 — Gate (profile `analyze`)

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/preflight.sh" --profile analyze --subject "$subject" && bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; copy_legacy_state_once'
```

If it exits `2`, show the report, point to `/drupilot-doctor`, and STOP with no
side effects. Rector/PHPStan/PHPCS need the dev toolchain; if it is not installed,
tell the user to run `/drupilot-setup` first and stop.

## Step 1 — Resolve subject, target, and current core requirement

```bash
!bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; \
  SUBJECT="${1:-$PWD}"; SUBJECT="$(cd "$SUBJECT" 2>/dev/null && pwd || echo "$SUBJECT")"; \
  echo "subject=$SUBJECT"; \
  echo "machine_name=$(subject_machine_name "$SUBJECT" 2>/dev/null || echo "?")"; \
  echo "type=$(subject_type "$SUBJECT" 2>/dev/null || echo "?")"; \
  echo "core_requirement=$(subject_core_requirement "$SUBJECT" 2>/dev/null || echo "<missing>")"; \
  echo "php_target=$(resolve_php_target)"; \
  echo "drupal_target=$(resolve_drupal_target)"; \
  echo "core_strategy=$(config_get_noalias DRUPILOT_CORE_TARGET_STRATEGY auto)"; \
  PROOT="$(subject_project_root "$SUBJECT" 2>/dev/null || true)"; \
  echo "draft_range=$([[ -n "$PROOT" ]] && plan_get .range.strategy "$PROOT" 2>/dev/null) $([[ -n "$PROOT" ]] && plan_get .range.constraint "$PROOT" 2>/dev/null)"; \
  echo "target_major=$(DRUPILOT_PROJECT_DIR="${PROOT:-$SUBJECT}" target_names_major)"; \
  echo "use_digests=$(config_get DRUPILOT_USE_DIGESTS_RULES true)"; \
  echo "digests_ref=$(config_get DRUPILOT_DIGESTS_REF main)"; \
  echo "generate_rules=$(config_get DRUPILOT_GENERATE_RULES ask)"' \
  -- "$subject"
```

If a cached `viability-report.md` exists for this project, read it first
(`project_state_dir`) so you know what to expect. Decide the **target
`core_version_requirement`** with the helper (not a static flag); use `--json` so
you can show the consequences:

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/core-strategy.sh" --subject "$subject" --phase port --json
```

It answers for the target major T (`target_major` above; P below is the major before
it, 10 for Drupal 11). For T 11 its `strategy` carries the 0.9 names (`keep-d10`,
`d11-only`), for another T the 1.0 ones (`keep-previous`, `target-only`).

**Decision point — let the developer own the core target (G4/G5).** This is one
of the most consequential choices in the port, so surface it as a tab with
**AskUserQuestion** (header "Core target") *unless* the run is autonomous
(`DRUPILOT_AUTONOMOUS=true`), `DRUPILOT_CORE_TARGET_STRATEGY` is already
pinned, or the setup's draft plan pinned an explicit range (`draft_range` above
starts with `explicit`: a `DRUPILOT_DRUPAL_TARGET` such as `^10.3 || ^11`, ADR
0021): then the range is that one, there is no tab, and the final plan below
takes it with `--range`. A pre-answer comes first, also in an autonomous run:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key CORE_TARGET --subject "$subject" --persist --json
```

When its `value` is not null (`auto` / `keep-d10` / `d11-only` / `widest`: for
Drupal 11 a 1.0 pre-answer, `keep-previous` or `target-only`, comes back under
its 0.9 name), it is the answer: no tab, the script already persisted it as
`DRUPILOT_CORE_TARGET_STRATEGY`; re-run `core-strategy.sh` above with
`DRUPILOT_CORE_TARGET_STRATEGY=<value>` to get its consequences and say so in one
line (if `env_override` lists the strategy, the environment variable wins). When
`value` is null (unset or invalid, already warned), continue. Make the **helper's
recommendation the first/default option**, and show the consequence of each from
the JSON (`recommended_core_version_requirement`, `require_php`, `version_bump`):

- **Keep Drupal P + T** (`^10 || ^11` for T 11, `^11.4 || ^12` for T 12, `^9.5 ||
  ^10` for T 10; `^P.N || ^T` when the module already declares a higher minor floor,
  its code uses a plugin attribute class that only exists from P.N, or the port
  replaces an API whose replacement only exists from P.N, such as `format_size()` from 10.2: the
  helper never lowers that floor) — widest support; declares a `require.php` floor
  (`<require_php>`); Drupal P compatibility is *declared* until Step 7b checks it
  statically on a Drupal P core (first run builds a cached reference core: ~200 MB,
  needs network). A Drupal 9 half is never checked (the toolchain starts at Drupal
  10): it stays declared. When P is end of life (10 for T 11), say so.
- **Drupal T only** (`^T`) — simplest; drops Drupal P (a **major** version bump if
  it was supported).
- **Let drupilot decide** — apply the helper's `strategy` verdict as-is.

Persist the answer so later runs don't re-ask: write the chosen strategy with
`prefs_set DRUPILOT_CORE_TARGET_STRATEGY <auto|keep-d10|d11-only>` (for a T other
than 11, `auto|keep-previous|target-only`), run with
`DRUPILOT_PROJECT_DIR=<drupal_root>` so it lands in the test-bed root's
`.drupilot.json` (env still wins). `run-rector.sh` reads it there to set Rector's
PHP floor, so a choice that is not persisted ports to the floor of `auto`.

**Resolve and freeze the final upgrade plan (AR-06, ADR 0018).** The setup froze
a draft plan in the root's lock; the port resolves the final one over it with
the answered strategy (add `--auto` in an autonomous run):

```bash
DRUPILOT_CORE_TARGET_STRATEGY=<the answered strategy> bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/upgrade-path.sh" --subject "$subject" --phase final --root "<drupal_root>" --freeze --json
```

With an explicit draft range (`draft_range` starts with `explicit`), pass that
range instead of a strategy, so the final plan keeps it:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/upgrade-path.sh" --subject "$subject" --phase final --range "<the draft_range constraint>" --root "<drupal_root>" --freeze --json
```

- **Exit 0**: the final plan is frozen; it may add hops or raise the core floor
  over the draft, never change the target, the PHP target or the test-bed. When
  `.target.preview` is `true`, this is a preview port to a pre-release core: say
  so in the summary, and treat its `hard_breaks` (core removals) as items a
  person must resolve.
- **Exit 2**: nothing was written. Show `.message` and `.choices`; a
  `final-changes-frozen` refusal means the setup's choices no longer hold (for
  example the PHP target changed since): send the developer to
  `/drupilot-setup` to re-plan, and stop. A `d7-auto` refusal also stops.

Then read the declared range and the `require.php` floor from the frozen plan,
never from a script's own output (H4):

```bash
DRUPILOT_PROJECT_DIR="<drupal_root>" bash -c '. "${CLAUDE_PLUGIN_ROOT}/scripts/lib/common.sh"; plan_get .range.constraint; plan_get .php.require_php'
```

The first line is the `core_version_requirement` to apply in Step 6; the second,
when present, the `require.php` to declare (the plan omits it when the range keeps
no previous major).
When the plan holds a `require.php` (for `^10 || ^11`, since Drupal 10 allows PHP
8.1 while the port needs a higher floor), add `"require": { "php": "<require_php>" }`
to `composer.json` using the **exact** value `plan_get .php.require_php` returns
(`DRUPILOT_REQUIRE_PHP_FLOOR=detect`, the default, derives the real floor such as
`>=8.1`; `target` keeps `>=<target>`). Also relay `php_floor_target_compatible`
(false → the code uses a construct newer than the target) and the
`declared-not-verified` Drupal 10 status (Step 7b checks it). Note the `version_bump` verdict for the
final summary. This target also drives which digests rules are safe (see Pass 2).
The legacy `DRUPILOT_KEEP_D10` still works as an explicit override.

## Step 2 — Load the procedure

Invoke the **minimal-port** skill for the exact commands, the three-pass order,
and the digests caveats. Keep a running list of which rules/changes get applied so
you can report it at the end.

## Step 2b — Record the pre-port test baseline (before any code change)

So that a red test after the port can be told apart from one that was already
red before it (e.g. a kernel suite that fatals on Drupal 11 before the port),
record the suite on the UNTOUCHED code, before Pass 1:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/tests/run-phpunit.sh" --subject "<subject>" --type all --baseline
```

It writes `test-baseline.json` in the state dir (never `last-test.json`) and
exits `0` even when the suite is red. Skip it when the subject ships no tests.
Run it also when a baseline exists: one taken on this same code before the site's
core update is kept ("Kept the baseline taken on Drupal X"), and what the update
broke then counts as a regression.
When it exits `2` (DDEV down, PHPUnit not installed — the port only gates
`analyze`), say that no baseline could be taken and continue: the port never
blocks on it, but every later failure will then count as a regression. Re-taking
it after Rector ran would compare the port with itself (the run warns when the
baseline was taken on the current code).

## Step 2c — Check the learned patterns (prevention, before any code change)

Pitfalls earlier ports of this project already hit are recorded in its pattern
catalog (`<Drupal root>/.drupilot/patterns.json`, or `DRUPILOT_PATTERNS_FILE`;
a `/drupilot-layers` set shares one, so what layer N learned is checked on layer
N+1). Scan the untouched subject with it (add `--catalog <file>` when a batch
context passes one):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/patterns.sh" scan --subject "<subject>" --json
```

Read-only, always exit `0`. Show the hits grouped by pattern (`by_pattern`: id,
hits, the fix that worked before, the module/layer it was learned from). Each
hit is a **must-check item** for the steps below: prevent it while porting
instead of repairing it after (the recorded fix is the starting point; the
`minimal-port` golden rules still decide). No catalog or no hit is normal for a
first module. Nothing to keep for the manifest: the learned patterns live in the
project's catalog (`patterns.sh list`), which Step 8b extends.

## Step 3 — Pass 1: official `palantirnet/drupal-rector` (apply)

The stable, maintained layer first. Always dry-run, let the user (or you, on their
behalf) review the diff, then apply. The script ensures a `rector.php` exists at
the Drupal root (rendered from the plugin template; one generated by an older
drupilot template is backed up to `.drupilot/backups/` and regenerated, a
hand-written one is left alone with a warning) and uses the upgrade plan's Drupal sets (each hop's set family per minor up to the test-bed's minor, plus the edge's always and breaking sets (ADR 0019; for a port from Drupal 10 to 11, `DRUPAL_100` to `DRUPAL_103`): read them from the plan block) plus
the PHP sets up to the floor of the core range chosen above (`php_floor` in the
JSON; an untouched `rector.php` rendered for another floor is regenerated),
minus the risky rules the template skips (Form API callbacks → closures,
`#[\Override]`, `readonly`, `(string)` casts, `__sleep`/`__wakeup` — see the
`minimal-port` skill §0). A narrow compat pass (`rector-compat.php`) runs
right after it whenever its list is not empty: the PHP deprecation fixes of the
window whose output still runs on the floor and that the floor's level set does
not run (the plan's `rector.compat_rules`, checked against the installed
Rector's rule audit, ADR 0030), such as an implicitly nullable parameter
becoming `?Foo` (`compat_status`, `compat_files`). `--json` lists the applied
rule names in `rules` and counts them per pass in `rule_hits` (`{official:
{Rule: files}, compat: {...}, digests: {...}}`); an `--apply` that changed
files keeps it as `rector-rules.json` in the state dir, which `manifest.sh`
reads for the manifest's `rector_rules` (Step 9). Undo or rewrite any applied hunk only with a
`--kind rector-revert --rule <Rule>` decision-log entry.

```bash
# Review what it would change:
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-rector.sh" --subject "$subject"
# Then apply it as the pipeline's upgrade stage (ADR 0028): the official pass,
# the extraction and the deterministic codemods, with a checkpoint first:
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/pipeline.sh" --subject "$subject" --stages upgrade --json
```

`pipeline.sh` needs the module in a git repository (its checkpoints are refs
under `refs/drupilot/stages/`; the real index and HEAD are never touched).
Without one, apply with `run-rector.sh --subject "$subject" --apply` as before. A
plan with no hop (a same-major port: 11.4 to 11.5) runs the stage too: Rector gets
the sets of the older majors and those of T up to the declared floor's minor, the
PHP floor's sets and the compat pass, and the codemods run. What a later minor
deprecated still works on all of T: it is listed as a soft deprecation, and a
raised floor (`--range '^11.5'` in the final plan) fixes it. Its exit 3
means the stage failed and the tree is back at its checkpoint:
`<state_dir>/stages.json` and `<state_dir>/upgrade-rector.json` (the Rector
`--json`) say why.

**Exit 3 means the official Rector pass or the compat pass after it crashed** (`[ERROR] Could not detect twig set.`, a PHP fatal,
per-file errors; `errors[].pass` is `1` for the official pass, `3` for the compat
pass): its output is not a "no changes" result and nothing should be
applied on top of it. A compat-pass crash with a healthy official pass points at
`rector-compat.php` first: regenerate it with
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/render-templates.sh" --subject <path> --only rector-compat --force`
before touching the toolchain. Show the diagnostic (installed vs known-good toolchain),
repair with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-toolchain.sh" --dir <drupal_root> --source reference`
(or fix `rector.php` when the toolchain already matches the known-good set), and
re-run the pass. The digests pass is skipped automatically after such a crash.
`errors[].pass` 0 with a message starting `DET-1:` is not a crash: Rector did not run (DDEV is down for a
root with a DDEV project, or an installed tool differs from the lock's pins). Start DDEV, or restore the pins
(`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/install-toolchain.sh" --dir <drupal_root>`) or accept the installed
versions (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/lock-sync.sh" --dir <drupal_root>`) — never `--source reference`
for it — and re-run.

## Step 4 — Pass 2: complementary digests layer (apply, version-filtered)

Only if `DRUPILOT_USE_DIGESTS_RULES` is true. These rules are **AI-generated,
experimental, and unlicensed** (PROMPT 2.1.1): clone-on-demand into the plugin
cache (never vendored), run them **after** the official pass, and **filter out**
any rule whose target API does not exist in the lowest core version you must
support — applying a rule that migrates a 11.2+ API would silently raise the
effective `core_version_requirement` and break on 11.0/11.1. When the target is
`^10 || ^11`, be especially conservative.

Procedure: **dry-run → participatory review → apply → validate**. Never apply
blind — this is unlicensed AI-generated code touching the developer's module, so
they decide.

```bash
# Dry-run first (clones/updates the digests cache, checks out DRUPILOT_DIGESTS_REF):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-rector.sh" --subject "$subject" --digests
# Structured view of what it would touch (pass2 = digests):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-rector.sh" --subject "$subject" --digests --json
```

**A pre-answer first.** When the `DIGESTS_RULES` pre-answer of the decision
point below has a `value`, it decides: `skip` applies nothing from this layer,
whatever was recorded.

**Then the recorded verdicts (replay).** The `--json` dry-run carries
`digests_review`: every rule it would apply with the developer's verdict for
this digests SHA and these sources (`accept`, `reject` or `pending`); rules
rejected earlier and rules the official pass already applies are filtered out
(`digests_filter`). `digests_review` is `null` when the digests pass did not
finish (exit 4, below): apply nothing from this layer. When
`digests_review.pending` is empty, every verdict is known: **ask nothing**, say
in one line that the recorded verdicts are replayed and that
`digests-decisions.sh --subject <path> --clear` forgets them to review again,
and apply. Otherwise review only the pending rules, as below, and record each
answer before applying:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/digests-decisions.sh" --subject <path> --accept <Rule,...> --reject <Rule,...> --reason "<why the rejected ones are left out>"
```

(an autonomous run records its safe default the same way, with `--auto`:
unflagged rules accepted, flagged ones rejected; and it passes `--auto` to every
`run-rector.sh --digests` call too. Those verdicts are marked as the autonomous
run's, so a later guided port asks the developer again). Then re-run the dry-run
(the rejected rules leave the config, and the apply checks its result against
that dry-run) and apply. Once the module has verdicts, an `--apply` runs the
digests pass only after a dry-run of these same sources and digests rules, with
a verdict on every rule that dry-run changed files with; otherwise it refuses
(exit 4) and says why: run the dry-run again and record the pending rules.
`digests-decisions.sh` refuses (exit 1) to record verdicts on sources changed
since the dry-run.

**Decision point — the developer owns the digests pass (G5).** Read the dry-run
diff and, for each change, note the **rule** and the **API/min-version** it
targets; **pre-flag** any rule whose target API was added *after* the floor you
are keeping (from Step 1 — e.g. an 11.2+ API while keeping `^10 || ^11`), since
applying it silently raises the effective `core_version_requirement`. Present the
review and a tab with **AskUserQuestion** (header "Digests rules", default
"Review and pick") — skip it only in an autonomous run, where the safe default is
to **skip** flagged rules. A pre-answer skips the tab, also in an autonomous
run: when `bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key DIGESTS_RULES --subject "$subject" --json`
returns a `value`, `apply-unflagged` applies every unflagged rule and `skip`
applies nothing (say so in one line). The per-rule review cannot be pre-answered.

- **Review and pick** — show the per-rule list (rule → target → files, flagged
  ones marked) and apply only the rules the developer keeps (record the kept
  ones as accepted, the others as rejected).
- **Apply all (unflagged)** — apply every rule that is not pre-flagged (record
  the unflagged as accepted, the flagged as rejected).
- **Skip the digests pass** — apply nothing from this layer (record every
  pending rule as rejected).

Before applying, suggest a git checkpoint (`git add -A && git commit`) so a
disliked digests pass can be dropped cleanly. **Never normalize `--no-verify`:**
check the repository's git hooks first —

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/contrib/git-hooks.sh" --subject "$subject" --json
```

— and when it reports hooks, commit normally and let them run (a longer Bash
timeout or a background run for a slow hook). Only if a hook cannot complete
here, run `git-hooks.sh --subject <path> --run-equivalents`, fix any failure,
commit with `--no-verify` only when `all_green` is true (the guard hook asks the
developer to confirm); `--run-equivalents` keeps the substitution in
`hooks-substitution.json`, which `port-report.sh` reads. An autonomous run never skips a hook: it keeps a hook-free checkpoint
with `make-patch.sh --local` instead. Then apply the accepted subset:

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-rector.sh" --subject "$subject" --digests --apply
```

**Exit 4 means only the digests pass crashed or was refused** (`status: "partial"`, `digests_status: "error"` with `--json`): the official result stands, the toolchain is fine — do **not** reinstall it. A refusal's message names its remedy (a new dry-run and the pending verdicts; an `all.php` drupilot cannot read whole; a frozen `implemented-digests.yml` it cannot read again). A crash (e.g. a broken upstream rule file): pin a known-good digests commit (`--digests-ref <sha>` / `DRUPILOT_DIGESTS_REF`) or skip the layer (`DRUPILOT_USE_DIGESTS_RULES=false`); the broken SHA is never frozen in the lockfile.

A rule the developer did not keep is recorded as rejected, so the filtered
config leaves it out of the apply — never silently apply a flagged rule they did
not accept.

## Step 5 — Pass 3: ad-hoc rules / manual fixes (per `DRUPILOT_GENERATE_RULES`)

For deprecations that **no** layer covers, behave according to
`DRUPILOT_GENERATE_RULES`:

- `ask` (default) — for each uncovered deprecation, read the relevant drupal.org
  change record / issue, then **confirm** with the user before either generating
  a small reusable ad-hoc Rector rule or applying the change manually.
- `auto` — generate the ad-hoc rule or apply the mechanical change without asking,
  but still report each one.
- `off` — only **report** the uncovered deprecation; do not touch the code.

Keep ad-hoc rules minimal and mechanical; do not slip refactoring in here.

## Step 6 — Minimal manual changes Rector cannot do

Apply only the mechanical compatibility edits, preserving behavior:

- **`info.yml` + `composer.json`**: set `core_version_requirement` to the frozen
  plan's `range.constraint` (Step 1, e.g. `^10 || ^11`) in the main `info.yml` **and every
  submodule's** with the helper (a submodule left on `^8.8 || ^9 || ^10` cannot be
  installed on Drupal 11; it also removes an obsolete `core: 8.x` key and bumps a
  test module only when it does not admit Drupal 11). Dry-run first, show the
  changes, then apply (substitute the requirement):

  ```bash
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/set-core-requirement.sh" --subject "$subject" --requirement '<range.constraint>' --dry-run --json
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/set-core-requirement.sh" --subject "$subject" --requirement '<range.constraint>' --json
  ```

  A missing `core_version_requirement` is blocking — the helper adds it. When the
  plan holds a `require.php` (`plan_get .php.require_php`, i.e. keeping Drupal 10),
  add `"require": { "php": "<require_php>" }` to `composer.json` using that exact
  value, so a D10 + low-PHP site is blocked at install, not at runtime.
- **Twig 3**: replace removed filters/functions and `{% spaceless %}` with their
  mechanical equivalents (whitespace control `{%- -%}` / `{{- -}}` for
  `spaceless`, never the `spaceless` filter, deprecated since Twig 3.12 — but
  leave an existing `{% apply spaceless %}` alone, it works on Drupal 11 and 12; `~`
  handling) only where the change is unambiguous.
- **CKEditor 5 / jQuery UI**: adjust libraries/usages where the migration is
  mechanical; if it requires real rework, **defer it to Phase 2** and record it.
- Anything that would change architecture, signatures broadly, or behavior →
  **defer to Phase 2**, do not do it here.

## Step 6b — Optional: plugin annotations → PHP 8 attributes (opt-in)

Converting plugin annotations is **not** a Drupal 11 requirement (annotations
keep working through Drupal 12), so Phase 1 never does it by default. Preview
what the optional pass would touch (read-only dry run, keep mode, limited to
attribute classes that exist on Drupal 10.3 so Drupal 10 stays reachable):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/convert-attributes.sh" --subject "$subject" --mode keep --max-since 10.3 --json
```

If it reports `changed_files` > 0 **and the run is not autonomous**, ask with
**AskUserQuestion** (header "Plugin attributes"; default **Skip**), unless
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key PORT_ATTRIBUTES --subject "$subject" --json`
returns a `value` (`skip` / `add`, also honored in an autonomous run): then act
on it without the tab and say so in one line.

- **Skip (recommended for a minimal port)** — leave the annotations; Phase 2
  (`/drupilot-refactor`, "PHP 8 attributes") converts them.
- **Add attributes, keep annotations** — say in the option text that it
  **raises `core_version_requirement`** to the dry run's
  `recommended_requirement` (e.g. `^10.3 || ^11`): the attribute classes only
  exist from Drupal 10.2 (`Block`, `Action`) / 10.3 (the other types), and
  PHPStan on an older core reports them as unknown (runtime is unaffected: older
  cores keep reading the annotation). Raising the floor drops Drupal < 10.3
  sites (a BC break: version bump per `core-strategy.sh`).

Strip mode (removing the annotations) is never offered in Phase 1. An autonomous
run skips this step. On **Add attributes**, apply and raise the floor explicitly:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/convert-attributes.sh" --subject "$subject" --mode keep --max-since 10.3 --raise-floor --apply --json
```

Then mirror the new floor in `composer.json` (`require.drupal/core`) when the
module declares one, record the choice (`log-decision.sh --kind manual-override
--what "Added plugin attributes (keep mode), core floor raised to <req>" --why
"<the developer's reason>"`), and report the JSON's `rule_hits` in the Step 9
summary (`--apply` keeps its rules and files in `attributes-rules.json`, which
`manifest.sh` reads; the decision-log entry carries the why). `restored_files` lists files the pass put back
(duplicate attribute or `php -l` failure) and `skipped_files` those already
half-converted by hand: report both. Step 7 validates the result (and Step 7b
checks the new floor when `^10` is still declared).

## Step 7 — Validate after each batch of changes

Run the formatter/autofixer, then the linters, then the deprecation-level
analyzer, then the port-safety gate. Leave the subject compiling with no blocking
deprecations.

```bash
# Autofix coding standards in the files the port changed only (Phase 1 keeps
# the diff minimal: untouched files are reported, never reformatted), then check
# what remains (uses the subject's own PHPCS ruleset when it ships one; the log
# says which ruleset was used):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-phpcs.sh" --subject "$subject" --fix --fix-scope changed
# Deprecation-level static analysis (DRUPILOT_PHPSTAN_LEVEL, default 2):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-phpstan.sh" --subject "$subject"
# Deterministic port-safety checks (gate):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/check-port-safety.sh" --subject "$subject" --json
# Core signature changes vs the declared core floor (gate):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/scan-signature-changes.sh" --subject "$subject" --json
# Pre-existing metadata hygiene (report only; refreshes the port report's table,
# and submodule-core-req must show no warning after Step 6):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/lint-extension-metadata.sh" --subject "$subject" --json
# Hard vs soft deprecations under DRUPILOT_SOFT_DEPRECATIONS (gate: blocking == 0):
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/run-phpstan.sh" --subject "$subject" --json | bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/classify-deprecations.sh" --subject "$subject" --json
```

**What "blocking" means — the soft-deprecation policy.** `classify-deprecations.sh`
splits PHPStan's deprecations: **hard** = removed in a Drupal major ≤ the target
major (e.g. `user_roles()`, removed in 11.0.0 — PHPStan reports "Function
user_roles not found."), **unknown** = no readable Drupal removal version (treated
as hard), and **soft** = removed in a later major (e.g. `user_load_by_name()`,
`user_load_by_mail()`, `text_summary()`, `check_markup()`, `user_cookie_save()`:
deprecated in 11.4.0, removed from 13.0.0 — they work on every Drupal 11 core).
Hard and unknown ones are blocking (`blocking` must be 0). Soft ones follow
`DRUPILOT_SOFT_DEPRECATIONS` (read it, do not ask): `report` (default) — leave the
code alone, list them in the report; `defer` — list them under deferred to Phase 2;
`fix` — follow each item's `action`: `fix` (the replacement exists at the declared
core floor, e.g. `loadByProperties()`), `fix-guarded` (it exists only on newer
cores, e.g. the `TextSummary` service from 11.4 → wrap it in
`DeprecationHelper::backwardsCompatibleCall()`), `defer` (nothing usable at the
floor). Never break a core the module still declares to remove a soft deprecation.

If PHPStan still reports blocking deprecations, iterate (back to the relevant
pass) until they are resolved or clearly attributable to something deferred to
Phase 2 (and recorded as such). Do not silence findings. **Never "fix" a sandbox
PHPStan finding by changing semantics** (e.g. `new static` → `new self`, a cast or
guard added only for the sandbox level, an API newer than the kept core floor):
if the finding comes from the sandbox itself (a class from a module that is not
installed here), document it as sandbox-only in the report instead.

**Port-safety gate.** `check-port-safety.sh` must exit **0**. Exit 3 means error
findings — a `create()` whose class lost (or never had)
`ContainerFactoryPluginInterface`/`ContainerInjectionInterface`, a removed `use`
still referenced, `new self(` in `create()`, a first-class callable/closure under
a Form/Render API callback key, a `private`/`readonly` property in a serialized
class, or a services/routing class name whose case differs from the file. Fix
each one (restore the interface/`use`/`new static`/array callable, make the
property `protected`) and re-run; in autonomous mode too — never ignore or
suppress them. Each finding says whether this port introduced it (diff against
the same pre-port git base as the local patch; pass `--base REF` if the port
was already committed). Warnings (e.g. `#[\Override]` while the core range
spans Drupal 10, pre-existing private/readonly properties) are reviewed and
listed in the report. An `#[\Override]` on a method the signature catalog dates
(`buildRevisionCacheId()` exists only from 11.3) is an error whenever the declared
floor is below that minor, `^11` included.

**Signature gate.** `scan-signature-changes.sh` must exit **0** too. It checks the
module against the verified catalog of Drupal 10 → 11 signature changes
(`.signature_changes` in `config/deprecations.json`) at the FLOOR of the
`core_version_requirement` you just set (`--core-floor X.Y` overrides): a
`ConfigFormBase` / `ContentTranslationController` subclass passing too few
arguments to `parent::__construct()` (ArgumentCountError on 11.0+), a module
method colliding with one core added later (`getOriginal()`/`setOriginal()` 11.2,
`buildRevisionCacheId()` 11.3) with an incompatible signature or an
`#[\Override]` below the floor, a `hook_entity_operation()`/`_alter()` that
REQUIRES the 11.3 `$cacheability` parameter while the floor is lower. Apply each
finding's `fix` the Drupal 10-safe way (forward `config.typed`; rename the
colliding helper and its callers; make the new hook parameter optional) and
re-run. Warnings (a method that silently becomes an override of core, a call to
an API newer than the floor) are decided and listed in the report; `info`
findings need no change. Tee the human output into `<state_dir>/change-log.txt`.

## Step 7b — Core matrix: verify every declared core (when the previous major is kept)

The validate loop only ever sees the test-bed of the target T. When the requirement
set in Step 6 still admits the major before it, P (`verify_cores` in the Step 1 JSON
has a leg of P: 10 for T 11, 11 for T 12; none for T 10, whose Drupal 9 half stays
declared) and `DRUPILOT_VERIFY_CORES` is not `off`, verify it statically on a real
Drupal P core once the loop is clean (see the `minimal-port` skill §6a):

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/verify-core-matrix.sh" --subject "$subject" --json
```

It runs the same PHPStan (the test-bed's exact phpstan-drupal toolchain) and
`php -l` on a cached reference core per extra leg (built once via `ddev exec
composer` in `<drupal_root>/.drupilot/cores/`, frozen in the lockfile), and lints
on the leg's lowest PHP (Drupal P's own minimum or the `require.php` floor) in a
`php:X.Y-cli` container. Only errors the test-bed baseline does not have count;
deprecations, missing contrib dependencies (sandbox), tests-only typing
differences, phpstan-drupal advisory rules and runtime-tolerated findings (more
arguments than an older core's method takes; the result of a newer core's
`: void` method used) never fail a leg. A baseline leg that cannot be analysed
makes the other legs `skipped` (declared-not-verified), never `failed`.

- **Exit 3 (`verdict: fail`)** — a real incompatibility on one of the cores (e.g. an
  `#[\Override]` on `buildRevisionCacheId()`, which only 11.3+ core declares; a
  class only Drupal 11 ships; a PHP 8.2+ construct under a `>=8.1` floor).
  **Decision point** — AskUserQuestion (header "Drupal 10 check"), skipped in an
  autonomous run (safe default: fix the code; if that is not mechanical, recommend
  `^T` in the report): **Fix the code (keep the range)** (default) · **Raise
  the floor** (e.g. `^10.3 || ^11`) · **Drop to `^T`** (persist with
  `prefs_set DRUPILOT_CORE_TARGET_STRATEGY d11-only`, `target-only` for a T other
  than 11) · **Keep it
  declared-not-verified** (recorded in the report). Re-run the matrix after a fix.
  A pre-answer replaces the tab, also in an autonomous run: when
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key D10_CHECK --subject "$subject" --persist --json`
  returns a `value` (`fix` / `raise-floor` / `d11-only` / `declared`), act on that
  option (`d11-only` is already persisted) and say so in one line.
- **`d10_support: verified-static`** — report it as a static verification
  (PHPStan + `php -l` on Drupal P.x.y, including the declared floor minor; the
  `d10_*` keys keep their 0.9 names and are about P, `prev_major`); the
  runtime is not exercised there.
- **`d10_support: verified-static-above-floor`** — clean, but only on a P.x
  newer than the declared floor (`d10_floor`; a `^P` leg resolves to the newest
  P.x). Report that the floor itself was not checked: an API added after it
  would still fatal there. Offer `verify-core-matrix.sh --cores <floor>,<T>`, or
  raising the floor to the checked minor.
- **A skipped leg** (network unavailable, a core that cannot install on the
  container PHP) — exit 0; `d10_support` stays `declared-not-verified`. Never
  block the port on it.

## Step 8 — Write the local patch (preview / test locally)

Once the subject compiles and validates, write a local `.patch` of the whole
port so the user can review it, apply it elsewhere, or test it before deciding to
contribute. This is offline (no network, no rebase) and only needs the module to
be under git version control; if it is not, the script warns and skips without
breaking the flow.

```bash
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/contrib/make-patch.sh" --local --subject "$subject"
```

It writes `MODULE-port-to-drupal-11.patch` next to the module (diff scoped to the
module subtree, new files included). The same script can name the patch with the
Drupal.org **issue-comment** convention — still offline, no push, no gate — if the
developer wants to attach it to an issue and test it now, contributing the Merge
Request later: pass `--issue ID [--comment N]` (this is what `/drupilot-patch`
does). The merge-verified patch (rebased onto `origin/BASE` and hard-gated to
apply cleanly) is the separate thing produced by `/drupilot-contribute`.

## Step 8b — Record what this port learned

List the candidates — the reverted Rector changes and post-port fixes of the
decision log (`rector-revert` / `post-port-fix` entries):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/patterns.sh" harvest --subject "<subject>" --json
```

For each candidate worth preventing (and any other pitfall the port hit — a
signature change, a hygiene defect that broke the tests), write a detector that
matches the **pre-port** code: a POSIX ERE (`grep -E`; no `\d`, no lookarounds;
check it with `git show <base>:<file> | grep -nE '<ERE>'`) and/or a
deterministic rule (`port-safety:<check>` of `check-port-safety.sh`,
`signature:<id>` of `scan-signature-changes.sh`). **Unless the run is
autonomous**, ask with **AskUserQuestion** (multiSelect, header "Learn"; every
proposed pattern pre-selected, plus "None"): which ones to record. In an
autonomous run, record only those whose detector you checked, and list the ids
in the summary for review. A pre-answer replaces the tab: when
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key LEARN --subject "$subject" --json` returns
`all`, record every proposed pattern whose detector you checked against the
pre-port code; `none` records nothing. Record each:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/patterns.sh" add --subject "<subject>" \
  --id <slug> --kind <rector-reversion|post-port-fix|signature-change|port-safety|hygiene|other> \
  --pattern '<ERE>' [--files '<globs>'] [--rule <ref>] \
  --why "<why it was needed>" --fix "<the fix that worked>" [--layer <N>] --json
```

A known id is upserted (`hits` + 1, this module appended to `seen_in`). The
catalog is a local, self-gitignored, hand-editable file — never part of a patch;
`patterns.sh remove --id <id>` undoes an entry and `patterns.sh export` prints
entries in `config/deprecations.json` format to propose upstream. Nothing new
learned → record nothing.

## Step 9 — Report

Summarize in English:

- **Applied**: which official-rector rules, which accepted digests rules (and
  which were filtered out and why), which ad-hoc rules / manual edits — with the
  final `core_version_requirement`.
- **Validation**: phpcbf/phpcs and phpstan status after the work (clean vs. what
  remains and why; sandbox-only PHPStan findings listed as such), the
  port-safety result (errors fixed, warnings reviewed), and the core matrix
  verdict per leg (`d10_support`: verified-static / verified-static-above-floor /
  failed / declared-not-verified).
- **Deferred to Phase 2**: anything non-mechanical (architecture, CKEditor 5 /
  jQuery UI rework, deeper API modernization) explicitly listed for
  `/drupilot-refactor`.
- A short, reviewable summary of the diff (files touched, nature of changes).
- **Local patch**: the path to the `MODULE-port-to-drupal-11.patch` written in
  Step 8 (or a note that it was skipped because the module is not under git).
- Next suggested step: `/drupilot-test` to adapt and run the test suite, then
  optionally `/drupilot-refactor`.

**The fixpoint gate.** Before the report card, check that the deterministic
lanes have nothing left. The pipeline's validate stage runs it (below); on its
own:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/fixpoint.sh" --subject <path> --json
```

It runs the extraction again on the tree as it is, then the codemods in
dry-run, and writes `<state_dir>/fixpoint.json`: the Rector changes still
proposed by the official dry-run (the digests rules never count), the codemods
that would still apply, and the open items of the processed lanes (`rector`,
`rector-custom`, `codemod`). Under `DRUPILOT_FIXPOINT=enforce` (the default)
a failure exits 3 and the port is not done: fix the items, run the validation
loop again, then `make-patch.sh --local` again (the local patch was written
before) and the gate once more. A tool with no verdict (`no_verdict_tools`) is
fixed by making that scan give one (its own run and log), then the gate again.
A change you reverted on purpose is accepted once logged
(`log-decision.sh --kind rector-revert --rule <Rule or recipe id> --file
<file>`). `<file>` is the module-relative path `fixpoint.json` lists; a later run applies
the change again unless it is skipped for that path: an official-pass rule in
`rector.php`, a compat-pass rule in `rector-compat.php` (both kept once edited
by hand), a codemod through the project's recipe overlay
`<root>/.drupilot/recipes.json`. Under `warn` a failure is reported and the port goes on:
name the items in the summary.

**Write the port report card (the trust + teaching artifact).** The manifest is
generated, never written by hand: `scripts/ai/manifest.sh` builds
`<state_dir>/port-manifest.json` from what the scripts recorded — the findings,
the worklist (by lane and status), the codemods applied, the Rector rules and
files of the applying run, the digests verdicts, the decision log and the git
diff against the port's base (files changed, and the manual edits: the files
neither Rector nor a codemod changed). Your only input is the **why** of the
items you fixed or decided by hand, keyed by worklist item id (the `id`s of
`<state_dir>/worklist.json`; an item you fixed stays nameable after the next
extraction drops it, through `<state_dir>/worklist-resolved.json`), and of each
file you edited by hand, keyed by its path relative to the module
(`src/Foo.php`: the report shows it next to that edit, or under "Also
explained" when Rector or a codemod changed the file too). Write
`<state_dir>/rationale.json` as `{"<item id or path>": "why"}` and pass it;
any other key is refused. A why is kept on later runs only while its file is
unchanged.
Every divergence (a Rector change reverted, a post-port fix, a behavior change, a
pre-existing bug, a tooling deviation) is logged with `log-decision.sh` as it
happens, never repeated here: `port-report.sh` merges the decision log. As the
port ran you should have **tee'd** the official Rector output, the digests pass
output and the final validate-loop PHPStan deprecation report into
`<state_dir>/change-log.txt` (under `$HOME`, never in the project tree);
`port-report.sh` pipes it through `explain-deprecations.sh` for the "changes,
explained" section. Then run the pipeline's last stages, which check the
fixpoint, generate the manifest and render the report (with a git repository;
without one, run `fixpoint.sh`, `manifest.sh` and `port-report.sh` in that
order, as their lines below show):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/pipeline.sh" --subject <path> --stages php,validate,report --rationale <state_dir>/rationale.json --json
# Without a git repository: the extraction of the ported tree first (the manifest
# refuses scans of other sources), then the manifest and the report.
bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/extract.sh" --subject <path> --stage validate
bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/normalize-findings.sh" --subject <path> --stage validate
bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/classify.sh" --subject <path>
bash "${CLAUDE_PLUGIN_ROOT}/scripts/ai/manifest.sh" --subject <path> --phase port --rationale <state_dir>/rationale.json --json
!bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/port-report.sh" --subject "$subject" --manifest "<state_dir>/port-manifest.json" --changes-log "<state_dir>/change-log.txt"
```

(Leave `--rationale` out when no item needs one; an earlier rationale is kept for
the keys still valid.)

The `php` stage checks the PHP window (every PHP from the plan's floor to its
target): the constructs a PHP of the window removed or deprecated, `php -l`
on each of those PHP versions, and PHPCompatibility (`run-phpcompat.sh`, an
alpha, report-only). They become `human` worklist items with a reason:
`removed-in-target-php` (from the construct scan or a `php -l` leg) and
`does-not-compile` block, and so does `fix-needs-php-above-floor` when the
floor's PHP does not compile the file. PHPCompatibility's items
(`removed-in-target-php`, `fix-needs-php-above-floor`,
`deprecated-in-php-window`) never block: report them.
Tell the developer about each blocking one and the file it is in. It is theirs
to fix (or the floor theirs to raise): never rewrite a removed construct on
your own, and never drop one from the report. `port-summary.sh --strict` exits 3
while one is open.

It writes `port-report.md` into the visible `.drupilot/` artifacts dir at the
Drupal root (and pulls the `preservation` verdict — with the baseline
comparison: regressions, pre-existing failures, tests the port fixed — from
`last-test.json` and the assessment verdict from `assess.json`). `port-report.sh` already defaults
`--changes-log` to `<state_dir>/change-log.txt`, so teeing the analyzer output
there is enough. Given the manifest, it also records the **ported** stage in the
subject's `state.json` (the per-module registry), so `/drupilot-status` and the
router move past `/drupilot-port`. `SendUserFile` it so it surfaces as a deliverable. The
report still renders from partial data, and never invents a value.
When it has a "What Drupal N will remove" section, name those modules, themes
and libraries in your final summary, in one line: nothing to do in this port.
End that summary with what the port cost so far, the one line this prints (leave
it out when it says `n/a` or `off`; never work out a figure yourself):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/analysis/port-cost.sh" --subject "$subject" --record
```

It also refreshes `port-summary.json` beside the report: the versioned machine
summary (`scripts/analysis/port-summary.sh --subject <dir> --json`: status,
effort, files changed, Rector rules, reverted rules, manual fixes, preservation,
core matrix, patch) that wrappers read instead of the Markdown; the manifest
carries `files_changed`, so the summary does not fall back to counting the patch.

## Step 10 — What next? (developer chooses)

Phase 1 is done. **Unless the run is autonomous** (`DRUPILOT_AUTONOMOUS=true` —
then just print the recommendation and stop, doing nothing outward-facing), put
the developer back in control with an **AskUserQuestion** fork (header "Next
step", default = the recommended option). A pre-answer replaces the tab: when
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/env/choice.sh" --key NEXT_STEP --subject "$subject" --json` returns
a `value`, route to it (`test` → `/drupilot-test`, `patch` → `/drupilot-patch`
local patch, `refactor` → `/drupilot-refactor`, `done` → stop) and say so in one
line. Contributing and the issue-comment patch are never pre-answered. Offer the
relevant subset of:

- **Run the tests** (`/drupilot-test`) — recommended: the green suite is the
  evidence behavior was preserved.
- **Get the local patch** (`/drupilot-patch`) — a `.patch` to test on another
  checkout now.
- **Patch for a Drupal.org issue** (`/drupilot-patch` → issue-comment option) —
  an issue-named patch to attach and test, contributing later.
- **Refactor to the Drupal 11 way** (`/drupilot-refactor`) — opt-in Phase 2.
- **Contribute upstream** (`/drupilot-contribute`) — opt-in; only offer for a
  contrib project on drupal.org, and **never** in an autonomous run.
- **Done for now** — stop here.

Act on the chosen option (route to the matching command). Phase 1 keeps behavior
identical and compatible with the target. When in doubt, defer rather than refactor.
