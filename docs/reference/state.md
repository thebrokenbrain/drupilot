# Per-module state

drupilot keeps one record per module/theme, `state.json`, in the same hidden state dir as `assess.json` and `last-test.json`: which stages were reached and when, and a snapshot of what a portfolio view needs. It is machine state, so it is hidden on purpose: it survives `git clean` or a rebuilt test-bed (otherwise the next step would restart at `/drupilot-port`), it can never leak into a patch, and one data dir holds every module's record, so `/drupilot-status --all everything` finds them all without walking your project trees. The visible `.drupilot/` folder keeps the human-facing reports; the record is rendered on demand.

The record is written by the flow, not by memory: `port-report.sh` records `ported` / `refactored` (from the manifest's phase), `run-phpunit.sh` records `tested` after a whole-suite run whose preservation is `verified` or `verified-partial` and carries every recorded run's verdict, `verify-core-matrix.sh` and `make-patch.sh` add their verdict and patch, and `/drupilot-setup`, `/drupilot-assess` and `/drupilot-contribute` record `setup`, `assessed` and `contributed` through `scripts/env/state.sh record`. `next-step.sh` (the router and `/drupilot-status`) and the post-edit hook read it.

| Key | Meaning |
| --- | --- |
| `schema` | Record version (`1`). |
| `subject`, `machine_name`, `type` | The module/theme directory (absolute), its machine name and type. |
| `drupal_root`, `ddev_project` | The test-bed (workspace) it lives in and its DDEV project name. |
| `origin`, `placement` | The developer's checkout a loose subject was placed from, and how (`move` / `symlink` / `copy`). |
| `stage`, `stages` | The highest stage reached (`setup` < `assessed` < `ported` < `refactored` < `tested` < `contributed`; it never goes down without `DRUPILOT_STATE_FORCE`), and the time each stage was last recorded. |
| `effort`, `assessed_at` | The assessment's S/M/L/XL verdict and when it was made. |
| `git` | `branch`, `commit` and `dirty` (uncommitted changes) of the subject's checkout. |
| `toolchain` | From the lock: `drupal_core`, `php_target`, `core_strategy`, `packages` (Rector, drupal-rector, PHPStan, coder, Drush, core-dev versions). |
| `tests` | The last recorded PHPUnit run: `status`, `preservation`, `executed`, `tests_failed`, group counts, `recorded_at`, `fresh` (computed on the current sources) and `stale_reason` (`sources-changed`, or `digest-algorithm` for a record of an older drupilot; see [Freshness](#freshness)). |
| `core_matrix` | The last core matrix: `verdict`, `d10_support`, `generated_at`, `fresh`, `stale_reason`. |
| `patch` | The last patch made: `path`, `kind` (`local` / `issue` / `contribution`), `at`. |
| `portfolio` | Set when the module is ported by `/drupilot-layers`: `dir` (the set) and `layer` (its porting layer), written by `state.sh record --portfolio DIR --layer N` (or `refresh`). |
| `created`, `updated`, `drupilot_version` | Record timestamps and the drupilot that last wrote it. |

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" show --subject web/modules/custom/foo   # one module, merged with the current verdicts
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" list --json                              # every record in drupilot's data dir
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" list --root ~/drupal-ports --json       # every module under a directory of workspaces
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" list --registry ports.txt               # one path per line (module dirs or dirs to scan)
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" record --subject web/modules/custom/foo --stage assessed --effort M
bash "$CLAUDE_PLUGIN_ROOT/scripts/env/state.sh" refresh --subject web/modules/custom/foo --portfolio web/modules/custom --layer 2
```

`show` and `list` are read-only (they never create a state dir); the table goes to stderr and `--json` puts the payload on stdout. A module ported before this record existed is still listed by `--root` or `--subject`, its stage derived from its older records.


## Cost

`usage/<session>.tsv`, in drupilot's data dir, logs when a Claude Code session worked on which module. `port-cost.json`, in the module's state dir, is the estimate `port-cost.sh --record` made from it, with the totals of each session in `by_session`, so it outlives the transcripts it came from. Neither holds any text of the conversation. See [What a port costs](../guides/port-cost.md).

## Freshness

A verdict is only shown as current while the module's sources are the ones it was computed on. Each record tied to a version of the sources — a test run (`last-test.json`) and the pre-port baseline (`test-baseline.json`), a negative control, a core matrix, the metadata lint, the Rector dry-run — keeps the `subject_digest` of those sources and `digest_algo`, the algorithm that computed it. The digest covers the PHP family (`*.php`, `*.module`, `*.inc`, `*.install`, `*.theme`, `*.profile`, `*.engine`), `*.yml`, `composer.json`, `*.twig`, `*.js` and `*.css`, skipping `.git/`, `vendor/` and `node_modules/`; a patch or issue text next to the module does not count. A verdict whose digest differs from the current one is reported stale (`fresh: false` above, "stale" in the port report); a baseline taken on the current code is noted as unable to show what the port changed.

drupilot 1.0 computes algorithm 2, which added Twig, JS and CSS. Every digest recorded by drupilot 0.9 (algorithm 1, no `digest_algo`) differs from it, so after an upgrade those records show as stale once (`stale_reason: "digest-algorithm"`, next to `fresh: false`; a record on changed sources has `"sources-changed"`): re-run the step to refresh them. Until then the next step after a green 0.9 test run is `/drupilot-test`, and a failing 0.9 verdict (a regression, a failed core matrix) keeps blocking `port-summary --strict`, because drupilot cannot tell whether its sources changed; a verdict on sources that did change is reported but never blocks.

`last-test.json` also keeps the **test legs** of the upgrade plan (`legs`). `CURRENT` is the run on the test-bed's PHP. `PHP_LOW` is the Unit and Kernel groups run again on the window's lowest PHP the bed core supports (`run-phpunit.sh --leg PHP_LOW`). The top-level `preservation` is the stronger of the two legs' verdicts, with the same values as before, and a red one makes `status` `failed`. A failure on the low PHP is classified against the baseline like any other, while a leg that could not run, or a narrowed or stale one, turns a verified suite into `verified-partial`. A test run on other sources keeps the `PHP_LOW` leg marked `stale` until it runs again, and the leg's time is in `meta.legs`.

Records that are compared or hashed between runs keep their timestamps under a top-level `meta` object, so two runs that compute the same result write the same bytes outside it: `rector-rules.json` keeps `meta.generated_at`, and `last-test.json` keeps when each negative control ran in `meta.negative_controls` (`recorded_at` stays where 0.9 put it).

!!! note "Experimental in 1.0"
    The records the next sections describe are new in drupilot 1.0, and their shape may still change in a 1.x
    release: the raw reports, `findings.json`, `worklist.json`, `actions.jsonl`, `assess.json` as `assess.sh`
    writes it (schema 1), `port-manifest.json` as 1.0 generates it (schema 1), `fixpoint.json`, the run manifests
    and `stages.json`. Apart from the keys 1.0 moved under `meta` (the timestamps, and `rector-rules.json`'s
    `subject`; above), the 0.9 keys of the records above
    keep their shape for all of 1.x.

## Raw reports and findings

drupilot 1.0 does not hand the analyzers' output to the model as it is. A stage first runs its deterministic tools and keeps their reports in the same hidden state dir, under `raw/`. `scripts/ai/extract.sh --subject DIR [--stage S]` writes one file per tool, `raw/<NN>-<stage>-<tool>.json`, where `NN` is the stage's place in [the pipeline](pipeline.md). The tools are Rector (a dry-run), PHPStan, PHPCS, the port-safety checks, the signature-change scan, the metadata lint, and the three PHP-window tools: the construct scan (`php-target`), `php -l` on each PHP of the window (`php-lint`, skipped without a Docker daemon) and PHPCompatibility (`phpcompat`, report-only; see [PHP and the core target](../concepts/php-and-core-target.md)), and the core-removals scan (`removals`: what the module takes from core that a major of the plan removes; see [Upgrade paths](../concepts/upgrade-paths.md#core-removals)). Each report is canonical: the Drupal root and the container path are stripped from its paths, its keys are sorted, and its timestamps are moved under `meta`. (The analyzers name files from the Drupal root; the port-safety, signature, metadata, PHP-window and removals reports name them from the module.) Two more files complete the stage:

- `<NN>-<stage>-anchors.json` holds the anchor of every line the reports name in a PHP file, computed once in the test-bed.
- `<NN>-<stage>-index.json` names the subject, the target major and each tool's exit code.

`scripts/ai/normalize-findings.sh` then turns a stage's raw files into `findings.json` (schema `schemas/findings.schema.json`, [ADR 0022](../contributing/adr/0022-findings-shape.md)). Each finding has a stable id, its file relative to the module, its anchor (the innermost `Namespace\Class::method` or function, the class for a line in a class body outside its methods, else `{file}`), its symbol, a normalized message and its occurrence. It also carries a severity, a `scope` and a `class`:

- `scope` is `current`, or `next-major` for a soft deprecation under the `report` or `defer` policy (`DRUPILOT_SOFT_DEPRECATIONS`).
- `attribution`, on a Rector finding only: `hunk` when its rule made the change at its line (the file had one applied rule, or one block of changed lines), or `file` when several rules changed several places in the file. Rector names the rules per file, so a `file` finding's rule changed some place in that file, maybe not this line.
- `class` is a deprecation's `hard`, `soft` or `unknown`, or `guarded` (a removed function that only the fallback of a `DeprecationHelper::backwardsCompatibleCall()` calls, which no core of the target runs: an info finding, never blocking), or `not-removed` (a function PHPStan cannot find that core still defines in a file it loads on demand, or that a `*.drush.inc` file calls: an info finding, never blocking), else `analysis`, `safety`, `signature`, `metadata`, `style`, `php-target`, `removal` or `rector`.

The id never includes the line number, so moving code keeps its findings' ids. Findings of different tools about the same symbol at the same anchor are merged, and `sources[]` lists each tool. `findings.json` also records each tool's verdict in `tools` (`ok`, `partial`, `failed` or `missing`; `php-lint` is also `skipped` when no leg could run, and `phpcompat` is `skipped` when it did not run and `partial` when it degraded), so a run where PHPStan crashed never reads like a clean one. A PHP-window finding has the class `php-target` and the rule `php-removed:<id>`, `php-report:<id>` (its fix needs a PHP above the floor) or `php-manual:<id>` (its fix runs on the floor; a row of `config/php/rules.json`), or, from a failed `php -l` leg on PHP X.Y, `php-floor:X.Y` (a higher PHP of the window compiles the file), `php-removed-syntax:X.Y` (only a lower one does) or `php-lint:X.Y` (none does), or, from PHPCompatibility, `php-compat-floor:<source>`, `php-compat-removed:<source>` or `php-compat-deprecated:<source>` (a finding no row covers: a warning, never blocking). A core removal has the class `removal`, the rule `removal:<detector>:<action>` and the removed name as its symbol ([ADR 0031](../contributing/adr/0031-core-removals-scanner.md)). It is a pure function of the raw files, the target major and the soft policy: the same raw files give the same bytes outside `meta`, which records the raw files' hashes and `findings_hash`.

## Worklist

`scripts/ai/classify.sh` turns `findings.json` into `worklist.json`, in the same hidden state dir (schema `schemas/worklist.schema.json`, [ADR 0024](../contributing/adr/0024-worklist-and-actions.md)). Each finding gets a lane, and the findings of one file, anchor and lane make one item. The lanes are, in priority order:

- `rector`: a Rector change, applied by its pass.
- `rector-custom`: a single Rector rule a recipe names (no recipe uses it yet).
- `codemod`: a deterministic fix from [the recipes](recipes.md).
- `ai-templated`: the AI fixes it following a recipe's text.
- `ai-free`: an error no recipe covers.
- `test-adapt`: either of the two above in a file under a `tests/` directory.
- `human`: a person decides. The PHP window's items carry a reason: `removed-in-target-php`, `does-not-compile`, `fix-needs-php-above-floor`, `deprecated-no-rule` or `deprecated-in-php-window` (see [PHP and the core target](../concepts/php-and-core-target.md)). So do the core removals: `base-theme-removed`, `removed-from-core`, `removed-dependency-no-release`, `removed-dependency-unverified`, `removed-dependency-replaceable` or `removed-test-theme` (a test's `$defaultTheme` names a removed theme: a warning).
- `deferred`: nothing to do in this port: a deprecation removed only in a later major, an info finding, or a style finding (Phase 1 keeps the diff minimal).

A recipe applies only when its conditions hold, its required core included: never above the declared floor. An item lists its findings, their recipes and templates, the files it may change, and whether it blocks the stage (an error finding outside `deferred`). Its status is `open`, `applied` or `deferred`.

`scripts/ai/apply-recipes.sh --subject DIR [--reextract]` applies the open codemods (pipeline step S6). Each application is one line of `actions.jsonl`, the machine record of what the recipes did: the finding, the recipe and its version, the outcome, and the file's hash before and after. Your `decisions.jsonl` of divergences is a separate file. The worklist is then classified again:

- a codemod that changed nothing, or failed, hands its finding to `ai-templated`;
- with `--reextract` (step S7), the tools run again on the new tree, and a finding a codemod could not clear goes to `ai-templated` too;
- a codemod whose change is no longer in the file (you reverted it) is tried again.

The same findings, recipes and actions always give the same worklist outside `meta`.

## Assessment

`scripts/analysis/assess.sh --subject DIR` computes the viability verdict ([ADR 0025](../contributing/adr/0025-assess-rubric-from-findings.md)). It runs the assess stage (extraction, findings and worklist), the core-target decision and the dependency check, then writes `assess.json` to the same hidden state dir (schema `schemas/assess.schema.json`) and `viability-report.md` to the visible `.drupilot/` folder. The verdict comes from three counts:

- `manual`: each call of a current hard or unknown deprecation that no Drupal Rector rule changes in the same function or method, plus each PHPStan `class.notFound` outside `tests/` for a class of Symfony or of Drupal core, its modules and themes included (the bed always has them, so the class was removed), each PHPStan `method.notFound` or `staticMethod.notFound` there for a method no class of the bed's core defines any more and each `loadIncludes.fileNotLoadable` of a `core/` file (what the target removed: on its own core PHPStan reports it as missing, not as deprecated), unless a Drupal Rector rule changes the same function or method, each call there that gives core too few arguments, and the signature and port-safety findings of severity `error`. Each finding is listed in `manual_items` with its finding id and its number of calls. The digests layer is not part of the assessment.
  `removed_on_target` counts what the target core removed and PHPStan therefore reports as missing instead of deprecated: `found`, `by_rector` (in a function or method a Drupal Rector rule changes) and `manual`.
- `hard_breaks`: the categories of `config/catalog/hard-breaks.json` (Twig 3, CKEditor 5, jQuery UI, jQuery 4, Symfony 7) that match at least one file of the module, plus the detectors of the core removals a person must resolve (a removed base theme, a removal with no replacement; a removed jQuery UI library counts once, under `jquery_ui`). `core_removals` lists every core removal with its action and files.
- `blocking_deps`: the `drupal/*` dependencies with no Drupal 11 release on drupal.org (offline, a dependency is `unknown` and does not block), plus each removed core module that no release of its contrib replacement covers (the removals scan reads the release feed itself, or the answer frozen in the lock).

The first rule that matches wins, and `rubric.rule` keeps it:

| Verdict | Rule |
|---|---|
| XL | `blocking_deps >= 1` or `hard_breaks >= 3` or `manual > 40` |
| L | `hard_breaks == 2` or `manual > 15` |
| M | `hard_breaks == 1` or `manual >= 5` |
| S | otherwise |

Soft deprecations and next-major findings never count; `next_major` lists what the major after the target removes from core that the code uses, and is absent when there is nothing. When Rector, PHPStan, the port-safety checks or the signature scan gave no verdict, the result is provisional: it goes to `assess-provisional.json` instead of `assess.json`, the stage is not recorded and the script exits 3. The script needs the test-bed's Drupal root and reads its settings there. `assess.json` also keeps `findings_hash`, `worklist_hash` and the module's digest, so the same tree, lock and drupal.org answers give the same document outside `meta`, which holds its time. The script records the `assessed` stage with the verdict as `effort`.

## Port manifest

`scripts/ai/manifest.sh --subject DIR [--phase port|refactor] [--rationale FILE]` writes `port-manifest.json` to the same hidden state dir (schema `schemas/port-manifest.schema.json`, [ADR 0027](../contributing/adr/0027-generated-port-manifest.md)). It is built from what the scripts recorded, never from memory: the worklist by lane and status, the codemods still in effect, the Rector rules and files of the applying run, the digests verdicts, the decision log, and the git diff against the port's base. A manual edit is a file the diff shows that neither Rector nor a codemod changed. The only input the model gives is the rationale, `{"<key>": "why"}`. The key is an item id of the worklist, the id of an item the port resolved, or the path of a file the port changed, relative to the module: the why of a manual edit goes into `manual_edits[].why`, and the resolved items it names into `worklist.resolved`. `classify.sh` keeps the resolved items in `worklist-resolved.json` (`{schema: 1, items: [{id, lane, file, anchor, reason, stage}]}`): each time it writes the worklist, the items the new one no longer has; a worklist of the assess stage starts the record afresh. With no git history, a path may name any file of the module; the why of a file a tool changed too is shown under "Also explained". Any other key is refused. A later run keeps the rationale of the keys still valid, but not the why of a resolved item open again: `rationale_hashes` records the hash each named file had when its why was given, and `rationale_stale` lists the files changed since, whose why the report shows as given before the change. The upgrade stage's worklist also restarts `worklist-resolved.json` with only the items it drops. `port-report.sh` renders the manifest with the decision log and the verification records of the state dir. The same records and tree give the same manifest outside `meta`.

## Fixpoint and runs

`scripts/analysis/fixpoint.sh --subject DIR [--stage S]` is the gate at the end of a port or a refactor. It runs the extraction again on the tree as it is, then the codemods in dry-run, and writes `fixpoint.json` (schema `schemas/fixpoint.schema.json`). The file lists the Rector changes still proposed, the codemods that would still apply, and the open items of the processed lanes. Those lanes are `rector`, `rector-custom` and `codemod`; the AI lanes join when their executor does. The Rector dry-run is the official pass: the digests rules, which you review during the port, never count. The gate converges only when the three lists are empty and every tool gave a verdict: Rector, PHPStan, and the port-safety, signature and metadata scans that feed the codemod lane.

`no_verdict_tools` names the tools that gave no verdict (`extraction` when the extraction itself gave none). A change reverted on purpose is accepted once the decision log records it (`log-decision.sh --kind rector-revert --rule R [--file F]`, where R is a Rector rule or a codemod's recipe id, and no `--file` covers every file): its Rector findings, codemods and open items move to `accepted_reverts` and never block. Its file is compared as the module-relative path (`log-decision.sh` stores it that way), and an entry that covers nothing on the tree is listed under `accepted_reverts.unmatched`.

`DRUPILOT_FIXPOINT` decides what a failure does:
- `warn`, the default before 1.0.0-rc.1, reports it;
- `enforce`, the default from 1.0.0-rc.1, exits 3, so the stage is not done;
- `off` skips the gate.

Each run is recorded in `runs/<run_id>/run-manifest.json` (schema `schemas/run-manifest.schema.json`), with the hashes it started from and the ones it produced. The run id is the UTC start time and the first hex digits of the inputs' hash. `DRUPILOT_RUNS_KEEP` (default 10) runs are kept per module.

## Pipeline stages

`scripts/ai/pipeline.sh --subject DIR [--stages ...]` runs the standard track's deterministic stages in the order of [the pipeline](pipeline.md): `upgrade`, `php` (the extraction with the PHP-window tools, normalized and classified), `validate` (the fixpoint gate) and `report` (the manifest and the report). See [ADR 0028](../contributing/adr/0028-pipeline-stage-contract.md). Before each stage it records a checkpoint of the module's tree, a ref under `refs/drupilot/stages/<run>/<stage>` that never touches your index or HEAD. A stage that fails puts the tree back at that checkpoint and stops the run.

The records are `stages.json` in the hidden state dir: each stage's status, reason, and input and output digests. A digest is the hash of the plan, the lock and the module's sources. A stage whose output digest is the current one is up to date and is not run again, so an interrupted port resumes at the stage that did not finish. A plan with no hop runs `upgrade` too: Rector has no Drupal set then, and applies the PHP floor's sets, the compat pass and the codemods (until 1.0.0-rc.1 it was skipped with reason `same-major`). A `validate` stage is up to date only while `fixpoint.json` says converged: a gate not converged in warn mode, run off, or with no output is recorded with the reason `fixpoint-not-converged`, `fixpoint-off` or `fixpoint-no-verdict`.
