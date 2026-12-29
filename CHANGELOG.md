# Changelog

All notable changes to **drupilot** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Add every notable change under **[Unreleased]** as you make it (grouped under
`Added` / `Changed` / `Deprecated` / `Removed` / `Fixed` / `Security`). On
release, rename `[Unreleased]` to the new version with a date, bump `version`
in `.claude-plugin/plugin.json` (the single version source; `marketplace.json`
carries none) to match, and tag the commit `vX.Y.Z`.

## [Unreleased]

## [1.7.2] - 2026-12-29

What a second invented site showed ("La Marea": Drupal 9.5 to 12 with six
modules and two themes, ported by 1.7.1).

### Added

- Port-safety checks (`check-port-safety.sh`):
  - `removed-usage`: each line that uses something core removed: the Twig tags
    `spaceless` and `filter` and `for ... if`, `.once()`, `$.cookie()`, the
    utilities jQuery 4 dropped, and the `entity.manager` service (errors);
    Bootstrap 3 on jQuery 4, the `teaser` and `metadata` variables of node
    templates, and `drush.services.yml` (warnings). The assessment counted the
    Twig and jQuery breaks, but the worklist had no item for them.
  - `entity-query-access-check` (error): an `entityQuery()` of a content entity
    run without `accessCheck()`.
  - `plugin-manager-attribute` (error): a plugin manager with an annotation
    class and no attribute class, which Drupal 12 refuses.
  - `list-builder-operations` (error): the `getDefaultOperations()` that Rector
    writes, a fatal error on Drupal 11.
- `deps-status.sh` lists the contrib projects that only a submodule needs
  (`submodule_dependencies` in its `--json`). They never block the module.
- `install-smoke.sh` says so when the error names another extension.

### Fixed

- `hook-not-collected` took `theme-settings.php` as a file Drupal 12 reads for
  hooks. It does not: the theme's settings leave its form with no error.
- Two different port-safety findings of one check on the same line were
  reported as one.
- `remove-toolchain.sh` puts back the constraint of a package drupilot pinned
  (`~12.0.1` had become `12.0.1`; `restored_constraints` in its `--json`), and
  `--configs` also removes `.ddev/config.testing.yaml`.
- `lint-extension-metadata.sh` proposed a dependency on a module that left core
  even when no release of it installs (`ckeditor`). It now says to drop the use
  first.
- The hard breaks of an assessment see `isArray()` and `isFunction()` in a
  minified library.
- `phpcbf` added an empty doc comment to a class that had none.
- The port report said that tests ran with the lenient dependencies when no
  test had run.
- `ddev-up.sh` said that no Drush installs on Drupal 12. drupilot's toolchain
  pins none.
- The nightly end-to-end run (`e2e.yml`) failed since Drupal 10 reached its end
  of life: its golden patch keeps `^10`, and the automatic strategy no longer
  does. `scripts/dev/e2e.sh` now asks for it (`keep-d10`).

## [1.7.1] - 2026-12-29

What an invented site showed ("El Fogon": Drupal 10.6 to 12 with five modules
and two themes, ported by 1.7.0).

### Added

- Port-safety checks (`check-port-safety.sh`):
  - `theme-registry` (error): what Drupal 12's theme registry stops reading
    with no error, so that a template renders without its variables:
    `template_preprocess_HOOK()` with no `initial preprocess`, the `file` and
    `includes` of `hook_theme()`, a Views plugin's `theme_file`, and the theme
    hooks core removed (`block_content_add_list`, `authorize_report`).
  - `tabledrag-attach` (warning): `drupal_attach_tabledrag()`, deprecated in
    11.5 and removed in 13.
  - `bytesize-null` (warning): `ByteSizeMarkup::create()` with a size that can
    be NULL, which `format_size()` took as 0.
  - `config-install-missing` (warning): a `config/install` file that depends
    on `field.storage.node.body`, which core does not install from 11.3 on.
  - `form-callback-missing` (error when the port adds it, else a warning): a
    `#submit`, `#validate` or `#process` function the extension never defines.
- `scan-removals.sh` reads the configuration an extension installs: a field
  type or a module that Drupal 12 removed, such as `text_with_summary`.
- Two soft deprecations core reports only when it rebuilds the container: code
  in a `.module` file, and `hook_requirements()` without
  `#[LegacyRequirementsHook]`. Both go away in Drupal 13.
- The deprecations catalog explains `renderPlain()`, `SafeMarkup` and
  PHPUnit's `withConsecutive()`.
- The hard breaks of an assessment see Twig's `{% filter %}` tag and
  `for ... if`, and jQuery's `.andSelf()` and the removed utilities of a
  minified library.
- The port report lists the errors left open that nobody explained.
- `config/pricing.json` has Claude Opus 5.6 and Sonnet 5.6.
- Docs: from Drupal 10 to 12 (`docs/guides/site-update.md`), and what Drupal 12
  changes in templates and installed configuration
  (`docs/guides/drupal-12.md`).

### Changed

- [ADR 0037](docs/contributing/adr/0037-what-2.0-would-break.md), what 2.0
  removes and renames, is accepted, with no date. Nothing changes in 1.x.
- `next-step.sh` recommends the port, not the tests or the contribution, while
  a core removal blocks it.
- The port report no longer calls a fix that core made necessary a problem the
  port introduced.

### Fixed

- `negative-control.sh` said a good test was `ineffective` when the module was
  inside a bigger git repository: `git apply` skipped the patch without a word.
  It now applies it, and stops when a change touches no file.
- `remove-toolchain.sh` lost the `allow-plugins` entries of packages that stay
  installed, because Composer drops them on `remove`. They are put back
  (`restored_plugins` in its `--json`).
- `phpcbf`, in `run-phpcs.sh --fix` and in the post-edit hook, added empty doc
  comments and a second `@file`, and garbled code that was commented out. The
  three comment sniffs behind it are now reported only.
- `run-phpunit.sh` called a group red on Drupal 10 and earlier when PHPUnit 9
  only had deprecation notices to list, so a baseline had failures that were
  not there.
- `refresh-artifacts.sh` found no changes once the port was committed: it now
  uses the base the port recorded.
- `patterns.sh` keeps the rule of a pattern it harvests, and takes globs
  separated by commas.
- A digests dry-run that proposed nothing is recorded as run. The port report
  said the layer was skipped.
- `install-smoke.sh` can install a theme: with the modules it and its base
  themes depend on, and without the strict check of settings that ship no
  schema.
- A library attached inside a Twig comment is no longer an undeclared
  dependency.

## [1.7.0] - 2026-12-28

### Added

- The assessment counts what the target core already removed
  (`removed_on_target` in `assess.json`, a line of the viability report): on a
  test-bed of the target PHPStan reports it as missing, not as deprecated, so
  "hard deprecations: 0" read as nothing to do. It says how many findings a
  Drupal Rector rule covers and how many are manual. The verdict is the same.

### Changed

- `run-phpcs.sh` passes PHPCompatibility the PHP window of the module's plan
  ("8.3-8.5"), as `run-phpcompat.sh` does, instead of the target alone
  ("8.5-"): a project ruleset that uses PHPCompatibility missed constructs
  newer than the floor the module declares.

### Fixed

- `core/js-cookie`, which Drupal 12 removed, was reported as a hard break with
  no replacement and blocked the port, although its change record names one:
  the finding now gives its steps (use `js_cookie/js-cookie`, depend on
  `js_cookie:js_cookie`, require `drupal/js_cookie`) and is a warning when a
  release of the project covers the range. Checked in a browser on a Drupal
  12.0.1 site: the theme's menu, broken without the library, opens and
  remembers its state again.
- The Drupal 12 guide and the toolchain data said no Drush installs on Drupal
  12: Drush 15 does, with a dev version of `chi-teck/drupal-code-generator`.
- drupilot credited drupal-rector's `ProtectedStaticModulesPropertyRector`
  with a change in every test class: the rule returns the `$modules` property
  even when it is already protected, and Rector counts that as applied. It is
  now credited only where the property changed, so it no longer counts as
  covering what a person must fix in the same class.

## [1.6.1] - 2026-12-28

### Changed

- Version data: Drupal 12.0.1, 11.5.1, 11.4.15 and 10.6.24 (SA-CORE-2026-020),
  and drupal.org's table of 2026-12-17, which says Drupal 11.4 and 11.5 do not
  support PHP 8.6.

### Fixed

- **The toolchain could not be installed on a new test-bed.** Composer 2.9 and
  later refuses a version with a security advisory, and every supported Drupal
  11 and 12 release pins `masterminds/html5` 2.12, which has several: the
  first `composer require` after creating the project failed. On the test-beds
  drupilot builds, throwaway and never served, it now turns that check off
  (`audit.block-insecure`), with a warning. On your own site the check stays
  on, and `install-toolchain.sh` says what was refused and what to do.
- The site-update guide's prompts say which copy of drupilot to run when
  several versions are on disk, and the guide explains how to update a site
  while the core release pins a package with an advisory.

## [1.6.0] - 2026-12-28

### Added

- [ADR 0037](docs/contributing/adr/0037-what-2.0-would-break.md), proposed:
  what a 2.0 would remove and rename. Nothing changes in 1.x.

### Changed

- A stage that starts from the inputs another stage was analysed with copies
  its reports instead of running Rector, PHPStan and the other tools again:
  on the lab site's acme_core the validate stage's analysis went from 34
  seconds to 1, with the same reports. The code, the Composer files, the
  lock, the DDEV and tool configs, the settings (`DRUPILOT_*` and
  `.drupilot.json`) and the other extensions of the site must all be
  unchanged; a crash, a `php -l` run without Docker or an unread release feed
  is never copied. `extract.sh --fresh` runs everything, and so does
  `DRUPILOT_DETERMINISTIC=false`.
- On a whole site, `ddev-add-ons.sh` removes the ddev-drupal-contrib commands
  meant for a module at the repo root (`poser`, `symlink-project`,
  `expand-composer-json`) while they are still the add-on's own.

## [1.5.0] - 2026-12-28

### Changed

- CI runs macOS's two gates (bash 5 and the stock bash 3.2) as two jobs at the
  same time, and the three slowest unit tests run their independent cases side
  by side. The checks are the same.

### Fixed

- `manifest.sh` refused the rationale of a worklist item fixed by hand when
  the pipeline then ran again from its upgrade stage, which starts the record
  of resolved items afresh. Such an id is kept, with a warning, when the
  subject's decision log names it; an id nothing names is still refused.
- A dependency on a module Drupal 12 moved to contrib that the site already
  requires (`composer-required`) was an info note the worklist deferred,
  although the module's info.yml still names it as core's: it is a warning
  now, in the human lane as a replaceable dependency (depend on
  `contact:contact`). A use of it in code, and a theme composer already
  provides, stay info notes.
- The viability report showed "?" as the replacement of a plugin annotation:
  it is now the first core minor that has the attribute of every annotation
  type the module uses (`config/plugin-attributes.json`: 10.2 for `@Block`).
- The viability report's hygiene table left the suggested fix empty ("-")
  although the metadata lint gives one ("Add '- acme_core:acme_core' to
  dependencies:").
- The install smoke test counted every runtime deprecation of the site as the
  subject's (29 for a theme). It still reports the total, and now how many
  name the subject (`own_deprecations`).
- PHPCompatibility's "no PHPCompatibilitySymfonyPolyfillPHP86 ruleset" note
  showed on every run; it shows once per Drupal root (the lock keeps the
  missing rulesets, `.phpcompat.missing`).
- The port manifest listed an info.yml whose only change is its
  `core_version_requirement` (what `set-core-requirement.sh` writes) as a
  manual edit with no reason; with no rationale for it, it now says so.

## [1.4.0] - 2026-12-28

### Added

- `remove-toolchain.sh --configs` also deletes the root configs drupilot
  rendered (`rector.php`, `rector-compat.php`, `phpstan.neon`,
  `phpcs.xml.dist`) while each is byte for byte the render the lock recorded
  and git does not track it, and PHPStan's `.phpstan-cache/`; an edited or a
  committed one is kept and listed.
- The site-update guide covers a site going from Drupal 11 to 12: the
  baseline on Drupal 11, the core modules and themes that moved to contrib,
  PHP 8.5 and Drush, the cache rebuild before `updatedb`, and a prompt.

### Changed

- The core range keeps no floor below the one of an extension of the same
  Drupal root the module depends on (its `dependencies:` and a custom base
  theme, outside core), read from that extension's frozen plan or its
  `info.yml`. In the 1.3 site test, acme_contact kept '^11.4 || ^12' while it
  needs acme_core, which starts at 11.5.
- The port report names the core the pre-port test baseline ran on. On your
  own site already on the target major (a baseline taken after the core
  update), it says that what the update broke shows as fixed by the port, not
  as a regression, and how to take the baseline on the old core.
- The install smoke test of a theme places a block in one of the theme's
  visible regions and checks that the page shows it: an HTTP 200 alone also
  passed with a theme that rendered nothing (a page template without its
  regions now fails; checked on the 1.3 site test's themes and on a theme
  built to fail).
- The metadata lint checks a theme too: a missing `base theme:` key, a base
  theme found neither in core nor in the site (a core theme the target
  removed stays with the removals scan), and a library of the theme's own in
  `libraries:` that its `libraries.yml` does not define (`theme-base`,
  `theme-libraries`).
- `core-strategy.sh` no longer gives a theme with no PHP of its own the PHP
  floor scan's advice (confirm it with PHPCompatibility) or the Rector
  replacements' one: its templates, libraries and base theme decide its
  compatibility.

## [1.3.1] - 2026-12-28

### Added

- `scripts/env/remove-toolchain.sh` takes drupilot's dev toolchain back out of
  your own site once the port is done. To port on a site, drupilot adds
  drupal-rector, Rector, PHPStan and its extensions, coder and
  `drupal/core-dev` to its `composer.json` and allows their Composer plugins;
  `install-toolchain.sh` now keeps what the site had first
  (`toolchain-origin.json` in the root's state dir), and the new script removes
  exactly what was added (`--dry-run`, `--yes`, `--json`), with Composer's
  `--minimal-changes`, so no other package of the site moves. A package the
  site already required keeps its constraint, and what it needs stays
  installed (`drupal/core-dev` needs coder and PHPStan). A test-bed drupilot
  built is refused: `/drupilot-clean` removes the whole bed.
- `pipeline.sh --output DIR` writes the report stage's `port-report.md` and
  `port-summary.json` there, so a module of a shared site
  (`.drupilot/modules/<machine>`) runs the whole pipeline instead of the
  manifest and the report by hand.

### Changed

- `pipeline.sh` keeps the stage checkpoints (`refs/drupilot/stages/<run>/<stage>`)
  of the newest `DRUPILOT_RUNS_KEEP` runs (10) only: a site's repository
  collected three refs per module and run.

### Fixed

- On a test-bed of the target major, the assessment did not count what the
  target removed and Rector does not fix: PHPStan reports it there as missing
  (`method.notFound`, `loadIncludes.fileNotLoadable`), not as deprecated. A
  method no class of the bed's core defines any more, and a core include file
  that is gone, are now manual items unless a Drupal Rector rule changes the
  same function or method. A method that only a narrower type has
  (`EntityInterface::set()`) is not.
- The assessment's port-safety and signature scans judged the core range of
  the `info.yml` before the port (`~11.5.0`) instead of the frozen plan's
  (`^11.5 || ^12`).
- `core-strategy.sh` named the default range (`^11.4 || ^12`) instead of the
  declared one it keeps (`^11.5 || ^12`) in its verification and composer.json
  advice, gave a minor at or below that floor as its example, and called the
  PHP floor of Drupal 11 itself "detected" when the code needed less.
- The port no longer logs a skipped `require.php` for a module with no
  `composer.json` when that floor is the previous major's own PHP minimum,
  which core enforces.
- A digests rule that renames or converts a hook implementation (such as
  `ConvertHookRequirementsRuntimeRector`) is pre-flagged in the review, so an
  autonomous run no longer applies a Phase 2 conversion that breaks a test
  calling the old function.
- The viability report called its deprecation count "PHPStan deprecation
  findings", although it also counts the deprecations drupilot's own scan
  finds where PHPStan cannot see them (an annotation, a runtime deprecation).

## [1.3.0] - 2026-12-28

### Fixed

- The Drupal 12 guide explains why a functional test counts one assertion
  fewer on Drupal 12 (core no longer asserts that the test's modules
  installed), and that a site updated from Drupal 11 needs a cache rebuild
  before `updatedb`.

- The toolchain data said no drush release installs on Drupal 12; it now says
  that drush 15.0.0-rc1 does, and why drupilot still pins none.
- A test that died before its tearDown, as in a pre-port baseline where the
  module cannot be installed yet, left its tables in the test database, often
  the site's own. `run-phpunit.sh` removes them after a failed run with core's
  `run-tests.sh --clean`.
- The contribution guard asked before commands that only read from Drupal.org's
  GitLab (a `git clone`, a `curl` GET of its API). It still asks before a push, a
  `glab mr`, an issue-fork remote, and a `curl` that sends anything there.
- `install-smoke.sh` reported a passing run as failed when PHPUnit colored its
  verdict line; it reads the output without colors.
- `core-strategy.sh` no longer warns that a PHP floor must be enforced with
  `require.php` when the floor is the previous major's own minimum, which core
  already enforces ("Drupal 11's own minimum is PHP 8.3, but this port's floor
  is 8.3").
- `deps-status.sh` (and so the assessment) called a dependency on contact,
  toolbar or another module Drupal 12 moved to contrib "Drupal core, always
  available" for a Drupal 12 target; its contrib release now decides.
- A module or theme that needs something Drupal 12 moved to contrib (the
  stable9 base theme, the contact module, ...) was reported blocked even when the
  site's `composer.json` already required that project: the scan read only the
  subject's own `composer.json`.
- The port-safety checks warn when the port writes `deleteAll()` in a file
  that reads cache items with allow_invalid (`get($cid, TRUE)`): drupal-rector
  replaces `invalidateAll()`, removed in Drupal 12, that way, and the deleted
  items can no longer be read (`cache-delete-all`).
- phpcbf (drupal/coder) can add a use statement above
  `declare(strict_types=1)` in a file that had none, and PHP then refuses the
  file. The port's autofix and the post-edit hook put the declare back on top.
- The toolchain install turned a project's `"allow-plugins": true` into a list
  of two plugins, so Composer then refused every other one (composer/installers
  included) and the next `composer require` failed. A project that allows every
  plugin is left as it is.

### Changed

- **Each module keeps its own frozen upgrade plan.** On a Drupal root with
  several modules, planning one replaced the plan of the one before: going back
  to it resolved it again, and a step could read the other module's core range.
  The lock now keeps them all (`upgrade_plans`, ADR 0036). A root with one
  module has the same lock as before, and existing locks need nothing.

## [1.2.1] - 2026-12-14

### Fixed

- `ddev start` and `ddev restart` failed ("did not find expected key") in every
  test-bed whose `.ddev/config.testing.yaml` came from drupilot 1.1.0 or 1.2.0:
  a JSON value in it had quotes that DDEV does not escape. The template escapes
  them (template 4), and a project with the old line is repaired before it is
  started.

## [1.2.0] - 2026-12-14

### Added

- **What a port cost**: when a port, a refactor or a test run ends, drupilot
  says about how much model usage it took, in tokens and at Anthropic's API list
  prices. It is also in `port-report.md`, `port-summary.json` (`cost`), the
  layer report and `/drupilot-status`, and on demand with
  `scripts/analysis/port-cost.sh`. It is an estimate, not a bill, worked out on
  your machine from Claude Code's own transcripts; nothing is sent anywhere.
  Only the requests that worked on the module count, subagents included. The
  prices are in `config/pricing.json` with the date they were checked; a model
  without one is reported in tokens. `DRUPILOT_COST_REPORT=off` turns it off
  (ADR 0035).

### Fixed

- `scripts/dev/release.sh` took the inventory that `claude plugin validate`
  prints since Claude Code 2.1.346 ("Provides", "Runs") for warnings and
  refused every release. A warning anywhere else still blocks it.

## [1.1.0] - 2026-12-13

### Added

- **Drupal 12 is a full target, and Drupal 10 is one too** (ADR 0034). A
  module or theme goes from any older major to Drupal 10, 11 or 12 in one
  port: 8/9 → 10, 8/9 → 11, 8/9 → 12, 10 → 11, 10 → 12 and 11 → 12. Nothing
  has to be opted into. Name the target in the request ("port this to Drupal
  12"), with `--target N`, or answer the setup's **Target major** tab, which a
  guided run now shows when nothing names one.
- **Updates inside one major**: a module on Drupal 11.4 goes to 11.5 ("update
  this to 11.5", `--target 11.5`, or `--target 11` for the newest). The plan had
  no Rector set for it before; it now gets those of the older majors and of
  every minor up to the module's declared floor. A named minor keeps the port off
  a site on an older one, and `resolve-workspace.sh --json` has `behind_minor`.
- Toolchain cells `10`, `11.5` and `12` (12.0.0), each installed and
  smoke-tested as one set in a lab bed. A cell can now belong to one core minor:
  a Drupal 11.5 bed gets its own, newer PHPStan and drupal-rector.
- The port-safety check `hook-not-collected`: from Drupal 12, core reads
  procedural hooks only from the `.module`, `.profile`, `.install` and
  `.theme` files. A hook in `<module>.views.inc`, `<module>.tokens.inc` or
  another include stops running with no error. The check also reports
  `hook_hook_info()` and `hook_module_implements_alter()`.
- The soft deprecations list the plugin annotations (`@Block`, removed in
  Drupal 13) and a theme's `.theme` file (deprecated in 11.5), which PHPStan
  cannot see: a module with two of them read "0 soft deprecations".
- The assessment and the port report say what the major after the target
  removes from core that the code still uses: a module updated to 11.5 that
  declares `drupal:toolbar` is told that Drupal 12 no longer has it
  (`next_major` in `assess.json`). It never counts in the verdict.
- `digests-decisions.sh --reason TEXT`: the port report shows why a digests
  rule was rejected, not always "rejected by the developer".
- `docs/guides/site-update.md`: the order of work, and a prompt, to take a
  whole site from 11.4 to 11.5 with drupilot porting its custom code.
- `verify-core-matrix.sh --json` has `prev_major`, the major its `d10_*` keys
  are about; `core-strategy.sh` answers for any target.

### Changed

- **The default target is Drupal 12**, not 11: a run that names none on a loose
  module builds a `-d12` test-bed at PHP 8.5 and declares `^11.4 || ^12`. A
  module inside a Drupal 11 site, and a test-bed an earlier drupilot built, keep
  Drupal 11. `DRUPILOT_TARGET_MAJOR=11` (or "port this to Drupal 11") gives the
  old default.
- Without `DRUPILOT_PHP_TARGET`, the PHP target is the frozen plan's, else the
  target major's own (8.3 for Drupal 11, 8.5 for Drupal 12), in every script.
- A port to Drupal 12 keeps Drupal 11.4 and later (`^11.4 || ^12`); the 1.0
  preview declared `^11.3 || ^12`. 11.3 gets no more security fixes.
- **A port to Drupal 11 now declares `^11` by default**, not `^10 || ^11`:
  Drupal 10 is end of life. `DRUPILOT_CORE_TARGET_STRATEGY=keep-d10`, or *Keep*
  in the Core target tab, still keeps it. A plan that is already frozen does
  not change.
- Rector runs the drupal-rector sets of every major from Drupal 8 on, not only
  those of the majors the port crosses, so calls left over from Drupal 8 and 9
  are rewritten too.
- Drupal 12 asks for a site on Drupal 11.5 first, as its release notes say; the
  removals and versions of Drupal 11.5 and 12 were read again on the stable
  releases.
- The reports, the issue text, the core matrix and the hard/soft split of
  deprecations speak of the target and the major before it, instead of Drupal
  11 and Drupal 10.
- The documentation page of the Drupal 12 preview is now
  `docs/guides/drupal-12.md`, and `docs/upgrading/1.0-to-1.1.md` lists the
  defaults that change.
- `DRUPILOT_ISSUE_TITLE` is empty by default, which means `Drupal <target>
  compatibility`; it was the fixed text `Drupal 11 compatibility`.

### Fixed

- One broken upstream rule no longer stops the whole digests pass: a rule whose
  constructor asks for a class the installed Rector does not ship is left out
  on its own (`missing-class` in `digests_filter.broken`) and the others run.
  The `drupal-digests` commit of 2026-12-12 has such a rule, so a fresh port
  ended its digests pass with exit 4.
- A module or theme pinned below the core it has to run on (`~11.4.0` on a
  Drupal 11.5 site) had no upgrade plan (`range-excludes-bed`). With `auto` its
  range is now widened to admit that core (`^11.4`).
- The core matrix failed a leg for an API that only a newer core has, although
  the call was guarded with `DeprecationHelper::backwardsCompatibleCall()`, as
  drupal-rector writes it: a correct port to Drupal 12 read "failed" on 11.4.
  Such a finding is now `tolerated`.
- The viability assessment counts as manual work a class that a module or theme
  of core no longer has and a call that gives core too few arguments, not only
  the classes of `Drupal\Core`: a module broken by both read "S, 0 manual".
- `lint-extension-metadata.sh` (`services-class`) reports a reference to a core
  module's service that the installed core no longer defines.
- The port report says that the digests layer ran and changed nothing, and that
  Rector rewrote 0 files, instead of "Skipped" and "n/a".
- `run-phpunit.sh --baseline` names the groups that crashed: "0 failing before
  the port" hid them.
- Test runs on Drupal 11.5 and 12 set `DRUPAL_DEPRECATION_FILTER_CONFIG`:
  11.5 deprecates `SYMFONY_DEPRECATIONS_HELPER` and 12 ignores it, so its
  deprecation handler ran. An untouched `.ddev/config.testing.yaml` is
  regenerated; it needs a `ddev restart`.
- `run-phpunit.sh --baseline` keeps a baseline of the same code taken on an
  older core: after a site's core update, a test the update broke counted as
  failing before the port.
- The viability assessment counts only the `{% spaceless %}` tag as a Twig
  break: the `spaceless` and `convert_encoding` filters still work on Drupal 11
  and 12. It gives the versions of a soft deprecation its catalog does not have
  (they were `?`).
- A worklist item no longer blocks for a PHPStan finding no Drupal version
  requires a change for: `new static()` in a `create()` method, a `\Drupal::`
  call or an `@internal` parent class (phpstan-drupal's opinion rules, which run
  on a site without drupilot's `phpstan.neon`), and wrong PHPDoc tags. They stay
  in the list.
- The modules of one site each keep their `viability-report.md`
  (`.drupilot/modules/<module>/`); each assessment overwrote the last one.
- `next-step.sh` no longer proposes contributing a module that lives in its
  site's own repository.
- Selenium is installed only for a module with FunctionalJavascript tests, and
  `port-plan.md` is written only for a verdict of M or larger: every port
  skipped both and logged it as a deviation.
- `run-phpunit.sh` runs on a DDEV site that never went through the setup: it
  gives PHPUnit DDEV's database and the site's address when the container has
  no `SIMPLETEST_DB`. Before, every test failed on it, and `--baseline` recorded
  them as failing before the port, which hid real regressions. A group whose
  tests could not start for that reason is now blocked (exit 2).
- **A command ignored the path it was given.** Claude Code counts arguments
  from 0, so `$1` in the commands was the second one: with
  `/drupilot-port <path>` the checks run when the command loads worked on the
  current directory, and with `<path> --no-confirm` the steps showed
  `--no-confirm` as the path. The commands use named arguments now, and
  `check.sh` refuses a `$N` in them.
- With jq 1.6 (Debian 12), `run-phpstan.sh --json` printed nothing when PHPStan
  crashed without a report, instead of the JSON that says it crashed: that jq
  accepts an empty input. The other readers of a tool's output are guarded too.
- A port to Drupal 12 no longer gets a Drupal.org issue titled "Drupal 11
  compatibility", a comment that says it ports to Drupal 11, nor a viability
  report and a port plan headed "Drupal 11".
- A theme with no PHP file (templates and CSS only) can be ported: PHPStan's "No
  files found to analyse" stopped its assessment and its port as a crash, and
  left its core matrix not verified.
- A theme's base theme is no longer reported as an undeclared dependency.
- The modules and themes of one site each keep their `port-report.md` too.
- The Rector rule audit failed with Rector 2.9, so on every current bed (all
  the toolchain cells but `11`) the compat pass ran on the shipped rule list
  alone. It reads Rector 2.9's rules now, and a failure says its reason.
- PHPStan now sees the functions of a core module's include files:
  `node_mass_update()` (`node.admin.inc`, deprecated in 11.3) read "function
  not found", and its deprecation was missing from the assessment.
- `drupilot.sh plan show` says why no plan resolves, instead of only naming the
  script that does.
- The port report counted the files Rector rewrote as changed even when every
  rewrite was reverted, and said "Remaining deprecations 0" with soft ones left.
  It now tells the rewrites from what the port changes, and says how many
  deprecations are only reported.
- `/drupilot-layers` still described its sandbox for a Drupal 11 target only.
- The port report of a Drupal 12 port said "PHP target 8.3" while the plan's was
  8.5.
- On Drupal 10 (PHPUnit 9) `run-phpunit.sh` counted 0 executed tests although
  they ran: core's test bootstrap changes directory, and PHPUnit 9 then wrote
  its log under `web/`. The output paths are absolute now, the coverage
  report's too.
- `core-strategy.sh` said "Drupal 11 enforces PHP 8.4 itself" when the PHP
  target was 8.4; Drupal 11 enforces 8.3.
- A target drupilot has no path to (Drupal 7 to 10) is refused with the target
  as the choice, instead of an error with no JSON.
- drupal-rector's `FunctionalTestDefaultThemePropertyRector`, which crashes the
  official pass on the current Rector, is skipped.

## [1.0.3] - 2026-10-30

### Added

- `scripts/tests/install-smoke.sh`: the install smoke for a subject that ships
  no PHPUnit test. It renders drupilot's own BrowserTestBase check
  (`templates/install-smoke-test.php.tmpl`) into
  `<drupal_root>/.drupilot/smoke/<machine_name>/` (never into the subject or
  the patch) and runs it with the bed's PHPUnit: the subject installs (core's
  strict config schema check included), serves the front page and
  `admin/config` and uninstalls, in the test's own database prefix. The
  result (`install-smoke.json`, with the runtime deprecations PHPUnit counted)
  shows next to the `not-verified-no-tests` verdict in the port report; it is
  install evidence, never a verdict. The test command, skill and agent run it
  when discovery finds no test (training run modules 03, 06 and 14: ports
  with no runtime evidence at all; views_complex_grouping passed on 11.4.11
  with 12 runtime deprecations and on 10.6.20, a missing config schema fails
  it).
- Port-safety check `event-dispatch-order` (error): a `->dispatch()` call
  whose first argument is an event name (`Events::NAME` or a string), alone
  or before the event, the Symfony 4.2 order, which Drupal 10's Symfony 6 rejects with a TypeError;
  PHPStan misses it when the dispatcher comes from `\Drupal::service()`
  (training run module 13, log_entity: its login hooks).
- The assess verdict counts as manual a PHPStan `class.notFound` outside
  `tests/` for a class of Symfony or of `Drupal\Core`/`Drupal\Component`,
  which the bed always has: the class was removed (log_entity extended
  `Symfony\Component\EventDispatcher\Event`). A missing contrib class still
  does not count (training run module 13).
- Port-safety check `migrate-dependencies-expand` (warning): a
  `->getMigrationDependencies()` call in a migrate field plugin
  (`src/Plugin/migrate/field/`) or a deriver while the range or the target
  admits Drupal 11.0. From 11.0 the call always expands the plugin IDs, which
  reads the migration definitions being built and can recurse until PHP runs
  out of memory; the fix reads `getPluginDefinition()['migration_dependencies']`
  (training run module 12, location_migration).
- `deps-status.sh` tells when a ready dependency's composer.json constraint
  admits none of its Drupal 11 releases (`constraint`,
  `constraint_admits_ready`, `ready_majors`; drupal/address `^1.8` while only
  2.x supports Drupal 11), in the table and in the viability report. The port
  skill reinstalls the subject's requirements after it widens a constraint, and
  the test skill checks them before the first run (training run modules 07
  and 12).
- Hard-break category `jquery4`: a JavaScript call of a jQuery 3 utility that
  jQuery 4, which core ships from Drupal 11.0, removed (`$.isNumeric()`,
  `$.trim()`, `$.isArray()`, `$.parseJSON()`, `$.isFunction()`, `$.type()`,
  `$.now()` and others).
  The material_admin theme (training run module 09) called `$.isNumeric()`,
  and only the port model noticed.
- Port-safety checks `test-abstract-suffix` and `test-field-ui-display-path`,
  run by the test skill, agent and command with the other test checks:
  - an abstract base class in a file named `*Test.php`: PHPUnit 10+ (Drupal
    11) throws "Class X is abstract" when core's configuration collects it,
    and `failOnWarning` fails the run although every test passed (training
    run module 08, pbf: `PbfBaseTest.php`); name it `*TestBase`;
  - a test's Field UI path ending in `/display` (`.../manage/<bundle>/display`,
    not a module's own route): from Drupal 11.4 Field UI serves an
    overview of the view modes there, and the default display form moved to
    `.../display/default`, which every core serves (fotorama_gallery and pbf
    both had to change it in the test stage).
- `scripts/env/install-subject-deps.sh` installs the subject's own Composer
  requirements (the libraries and contrib modules its `composer.json` lists)
  into the test-bed; `/drupilot-setup` runs it after the toolchain (step 3d).
  Before, nothing installed them: PHPStan reported their classes as not found
  and a test could not enable the module (training run module 06,
  twig_extender, whose `fightbulc/moment` gave 7 errors). A requirement
  Composer cannot install is reported as a blocker (exit 3); on your own
  project the script only lists the missing packages.

- Port-safety check `config-schema-sequence`: a config schema `sequence:` that
  lists its item type (`- type: string`), a form deprecated in 8.0.0 and
  removed from Drupal 11, where the items lose their type and saving the
  configuration throws `SchemaIncompleteException` (training run module 01,
  filelog: its settings form failed on Drupal 11 and only its Functional test
  showed it). An error before and after the port, so the assessment counts
  it and the port fixes it.
- Port-safety check `test-phpunit-api`: a PHPUnit method that exists only from
  PHPUnit 10, such as `$matcher->numberOfInvocations()` (PHPUnit 9 calls it
  `getInvocationCount()`), in a test while the range admits Drupal 10. Rector's
  `WithConsecutiveRector` writes it when it removes `withConsecutive()`, so the
  test failed on Drupal 10 (filelog). The test skill, agent and command run it,
  and the skill says to count the calls with a local counter.

### Fixed

- `install-subject-deps.sh` installs the subject's test requirements too,
  with `--dev` after the runtime ones: its `composer.json` `require-dev`
  without the bed's toolchain and the `info.yml` `test_dependencies` the
  composer.json does not list (`dev: true` on each JSON item). mobile_number's
  `MobileNumberClassTest` failed in `setUp()` with "missing modules sms" until
  the test stage installed drupal/smsframework by hand (training run
  module 15).
- `verify-core-matrix.sh` no longer fails a leg on findings that cannot break
  the code there: a PHPDoc-only report (`varTag.*`, `phpDoc.*`,
  `*.phpDocType`, `generics.*`, `missingType.*`) is `advisory`, and a
  `property.notFound` on a magic property core keeps through `__get()` (the
  lifecycle catalog's `scan.magic_property`, `$original` from 11.2) is
  `tolerated`. mobile_number's 11.4 leg failed on three `@var` tags at odds
  with the typed `ItemList::getIterator()` and a test's `$field->original`,
  so `port-summary --strict` reported the port blocked (training run
  module 15).
- `discover-tests.sh` and `run-phpunit.sh` find the tests of the subject's
  submodules (`modules/<sub>/tests/src/<group>`, a nested extension with its
  own `*.info.yml`; `subject_test_dirs` in `subject.sh`): `run-phpunit.sh`
  runs one PHPUnit per directory and records every test; a directory whose
  run died without any test result while another one ran is listed in the
  group's `crashed_dirs` and classified on its own against the baseline
  (`dir-crashed`: a regression, or not baselined when it crashed there too).
  A subject whose
  only tests sat in a submodule was reported `not-verified-no-tests`, and
  the port took no baseline (training run module 13, log_entity).
- The ddev-environment and test-adaptation skills forbid stopping, deleting or
  pruning a DDEV project or a Docker container, network or volume drupilot did
  not create for the subject, even in an autonomous run: when Docker ran out
  of address pools, a test run deleted seven networks of other projects to
  start its bed (training run module 12). Such a shortage is reported for the
  developer to resolve.
- `run-phpunit.sh` runs the Unit, Kernel and Functional groups with
  `SIMPLETEST_BASE_URL=http://localhost` when the DDEV add-ons set the
  container's value to `http://web` (FunctionalJavascript keeps it: Selenium,
  in another container, needs it). A Functional test that expects the
  client address `127.0.0.1`, as on core's CI, failed there although the
  module was right, and the verdict said regression (training run module
  11, nodeviewcount: 2 of its 10 tests).
- `discover-tests.sh` lists the test classes in a SimpleTest-era location
  (`src/Tests/`, a top-level `Tests/`) under `legacy`: PHPUnit never reads
  them, so a module with five test classes there was reported as having no
  tests until the test stage found them (nodeviewcount, like_dislike). The
  test command and skill move them first.
- `deps-status.sh` classifies an unsupported (abandoned) drupal.org project by
  its releases instead of calling it "not on drupal.org", and reads each
  release's core compatibility as a constraint (`>=8.9 <11` does not admit
  11). image_resize_filter depends on `ckeditor`, unsupported with releases
  for `^9.4 || ^10` only: the assessment counted no blocking dependency and
  said S (training run module 10).
- `verify-core-matrix.sh` compares the legs' PHPStan errors with each union
  type normalized: the same error worded `bool|StreamWrapperInterface` on
  Drupal 10 and `StreamWrapperInterface|false` on Drupal 11 (core's doc block
  changed) made every leg fail with "errors only on this core", and Drupal 10
  support "failed" (image_resize_filter).
- The core-removals scan reads the code's references to a module core moved
  to a contrib project, not only its info.yml line: a port that drops
  `drupal:ckeditor` from info.yml while the plugins still extend a
  `Drupal\ckeditor\` class keeps the blocking dependency (no release of the
  `ckeditor` project covers Drupal 11), so the port summary no longer says
  "ported" with no blocker (training run module 07, ckeditor_oembed). Such a
  reference follows the project's releases (rewrite, verify, blocked,
  composer-required) instead of always being a hard break.
- `/drupilot-assess`, `/drupilot-port`, `/drupilot-refactor` and
  `/drupilot-test` pass the subject to their preflight, which then reads the
  DDEV project of the subject's Drupal root: run from another directory, the
  Selenium add-on was always reported missing although it was installed
  (training run module 05, fotorama_gallery). `run-phpunit.sh`,
  `run-phpstan.sh`, `run-phpcs.sh` and `convert-attributes.sh` pass their
  subject to their own preflight for the same reason (module 09).
- A "Function X not found" that is no removal no longer counts as blocking
  work: `classify-deprecations.sh` gives the new class `not-removed` to a
  function the subject's core defines in a file core loads on demand
  (`locale.fetch.inc` and the like, which PHPStan cannot see; the finding
  names the file) and to one a Drupal 8 era `*.drush.inc` calls (Drush 9 and
  later never load it). Reported as info, never blocking: in training run
  module 04 (drush_language) 14 such findings made the verdict L.
- `verify-core-matrix.sh` adds `drush/drush` (the major each leg's core
  admits) to its reference cores when the subject has Drush commands: every
  Drupal 10 leg failed on the missing Drush classes, and the port model
  installed Drush in the cached cores by hand (drush_language). A cached core
  built without Drush is rebuilt for such a subject.
- The port report counts the official Rector pass alone: `run-rector.sh`
  keeps the files of the official and compat passes apart from the digests
  pass's in `rector-rules.json`, so a digests-only change no longer reads as
  "Rector (official pass): 1 file(s) changed". A digests rule follows its
  latest verdict: one applied, then rejected and reverted, is listed as
  rejected only, not as applied and rejected at once (training run module
  03, like_dislike).
- A core requirement that names 11 only as the bound excluding it, such as
  `>=8.9 < 11.0.0-stable`, no longer counts as Drupal 11-compatible: the `auto`
  strategy kept it verbatim (keep-current) and setup then refused the plan
  (`range-excludes-bed`), so no stage could run (training run module 03,
  like_dislike). The strategy now asks whether the range admits the target
  major, as the plan does; it recommends `^10 || ^11` there, and keeps an
  open range such as `>=9.3 <12` that admits 11 without naming it.
- The core floor follows `watchdog_exception()`: its replacement
  `Error::logException()` exists only from 10.1, so a port that keeps Drupal 10
  declares `^10.1 || ^11` from the assessment on, instead of a `^10 || ^11`
  that the 10.0 static leg then rejected (filelog). A lifecycle entry may name
  a `replacement_member`, for a class that older cores have without that
  method: only a call of `Class::member()` then counts as using it.
- Rector no longer promotes constructor properties in the port
  (`ClassPropertyAssignToConstructorPromotionRector` joins the denied rules):
  a style rewrite, never a compatibility fix, that rewrote a constructor's
  changes to its parameter into changes to the promoted property (filelog's
  `LogMessage` lost its placeholder prefixes, so messages were no longer
  substituted) and moved doc blocks into the parameter list.

## [1.0.2] - 2026-10-29

### Added

- `scripts/analysis/refresh-artifacts.sh` brings a port's artifacts up to the
  module as it is, after a stage that changed it without regenerating them.
  It runs the core matrix again when `core-matrix.json` is of other sources
  (at the PHPStan level the previous run used; only a failing baseline leg,
  the target major, fails the step, every time: the Drupal 10 support is the
  port's decision and is reported), regenerates the local patch, runs
  the pipeline's `php` and `validate` stages, which run only when their inputs
  moved, so the fixpoint gate judges the changed files too (without git,
  `fixpoint.sh` unless the worklist is current and the gate converged on it),
  and renders the manifest and `port-report.md` with the last test run,
  recording no stage. Each step says whether it ran, was up to date or was
  skipped (`--json`, `--dry-run`, `--skip`, `--output` for a layer run's
  per-module report); a failed step exits 3. `/drupilot-test` (Step 6), the test-adaptation skill and the
  orchestrator's test stage run it once the suite has run, and the pipeline
  catalog's test stage gains the `refresh` sub-step. Porting preserve_changed
  showed the gap: after the test stage adapted the tests, the local patch,
  the core matrix and `port-report.md` were all left from before, and the
  report still said nothing of the test run.

### Changed

- `port-report.sh` without `--manifest` renders the module's own
  `port-manifest.json` (the one `manifest.sh` writes to the state dir) when
  there is one, and says so. It used to render from the cached state alone and
  showed `require.php` "none" and the version bump "n/a" with no warning. Only
  a `--manifest` given records the stage, as before.

### Fixed

- A read of the magic property `$entity->original` is now a deprecation
  drupilot reports. Core deprecated getting, setting, checking and unsetting it
  in 11.2.0 and removes it from 12.0.0, where a read returns NULL with no error;
  PHPStan cannot see a magic property, so a module that reads it got "0
  deprecations" in the assessment and the port report. `run-phpstan.sh --json`
  now scans the module for the deprecations PHPStan cannot see (a lifecycle
  entry of `config/deprecations.json` with a `scan` block:
  `EntityBase::$original`, verified in core source on 10.6.x, 11.1.x, 11.2.x,
  11.3.x, 11.x and 12.0.x) and lists them in `drupilot.runtime_deprecations`
  with the runtime notice core gives for each operation; the deprecated
  callable of a `DeprecationHelper::backwardsCompatibleCall()` whose version is
  at most the deprecation's (drupal-rector's own backwards-compatible form) is
  left out, and PHPStan's own totals and files are unchanged. `classify-deprecations.sh` classifies them like
  PHPStan's (soft for a Drupal 11 port, hard for 12) and also recognizes the
  notice itself in a pasted PHPUnit log; `normalize-findings.sh` makes them
  catalog findings, rule `runtime-deprecation:<id>`; the assessment counts
  them, the port report lists them under "Soft deprecations", and
  `manifest.sh` counts a hard one in `deprecations_remaining`. The
  generated recipe of a property no longer reads `EntityBase::$original()`.
- A test class or method whose PHPUnit attribute makes PHPUnit 10 and 11
  ignore its doc-comment metadata is now a port-safety finding:
  `test-phpunit-metadata` (`config/port-checks.json`, `attributes_from` 11.0,
  verified in PHPUnit's source and on the lab beds). PHPUnit reads the
  metadata of a class, or of one method, from its attributes as soon as it
  has one, so the `#[RunTestsInSeparateProcesses]` the digests layer added to
  preserve_changed's Kernel test made it lose its `@group` (the test fell into
  the group "default", and core's `run-tests.sh --list` failed), and its
  method's relative `@covers ::preSave` became invalid without the ignored
  `@coversDefaultClass`. The finding names the annotations with no attribute
  twin and the twins to add (`#[Group('preserve_changed')]`), keeping the
  annotations while the range admits Drupal 10, whose PHPUnit 9 reads only
  them: an error when the port added the attribute or when its range change
  made the metadata break, a warning otherwise. A method's `@covers` and
  `@uses` are left alone (no attribute can carry them on a method, and a
  hidden one is never read); a `@testWith` counts only next to a
  `DataProvider` or `TestWith` attribute (PHPUnit reads it otherwise), a
  `@requires` only when it is PHPUnit's; the twins carry their arguments
  (`#[PreserveGlobalState(false)]`, `#[DataProviderExternal(...)]`,
  `#[RequiresPhpExtension('apcu')]`, `@requires PHP 8.1` ->
  `#[RequiresPhp('>= 8.1')]`, class names fully qualified); every class of a
  file is read. The test-adaptation skill, the test engineer and
  `/drupilot-test` add the twins and run the check. The optimizedb port of
  1.0.1 has the same latent defect in its three Functional tests.
- A rationale can now explain what the port resolved and why it edited a file
  by hand. The model writes it against the worklist it saw, and the extraction
  after its fix drops the item it fixed, so `manifest.sh` refused the id (exit
  1): the pipeline's report stage failed and ran again without a rationale,
  and the port report listed the manual edits bare. `classify.sh` now keeps
  the items a new worklist drops in `worklist-resolved.json`, a rationale may
  name them (the manifest lists them under `worklist.resolved`, the report as
  "resolved by the port"), and a key may also be the path of a file the port
  changed: its text becomes that manual edit's `why` (a file a tool changed
  too is shown under "Also explained"; with no git history any file of the
  module may be named). A why given before its file changed (the test stage's
  edits) is kept and shown as such (`rationale_hashes`, `rationale_stale`),
  the why of a resolved item open again is dropped, and each port starts
  `worklist-resolved.json` afresh (the assess stage empties it, the upgrade
  stage keeps only what it drops). Any other key is still refused (ADR 0027,
  amended).

## [1.0.1] - 2026-10-28

### Added

- The plugin icon, `.claude-plugin/icon.png`: the mascot of the docs logo, cut
  to a 720×720 square. The plugin directory takes its listing icon from it,
  once, the first time the plugin is submitted, and `claude plugin validate` no
  longer warns `ICON_MISSING`. Validate never reads the icon's size in px or
  checks that the file is complete, so `tests/unit/plugin_icon.sh` holds the
  directory's limits: a complete, square PNG of 512 to 2048 px a side, under
  2 MB.

### Fixed

- A test whose `$defaultTheme` names a theme core removed (`seven`, `classy`
  and `stable` left core in 10.0) is now a finding of `scan-removals.sh`:
  detector `test-theme-removed`, action `test-update`, a warning and never a
  hard break. The test no longer starts on the target ("Unknown themes"), and
  the assessment missed that test work: porting the Drupal 9-only optimizedb
  module showed it. The worklist item's reason is `removed-test-theme`.
- A `usort()`, `uasort()` or `uksort()` comparator that returns a bool
  (`return $a > $b;`), deprecated since PHP 8.0, is now reported. Drupal's
  test runner turns that notice into a failure, and no analyzer drupilot runs
  saw it. `php-target.sh` finds it with a scan of its own, for a construct
  that spans lines (`detect: "scan:sort-bool-comparator"` in
  `config/php/rules.json`, row `p80-sort-bool-comparator`: a report-only
  warning whose fix, `<=>`, runs on the floor). The scan follows the closures
  and arrow functions written inline, not a named callback; a negation that
  something else applies to (`!$a - !$b`, `!$a <=> !$b`) is not a bool.
- The recommended core range no longer promises a Drupal 10 minor the port
  cannot run on. `format_size()`, removed in Drupal 11, is replaced by
  `ByteSizeMarkup`, which exists only from 10.2, yet a keep-Drupal-10 plan said
  `^10 || ^11`, and only the core matrix caught it at port time (on
  optimizedb, the model then re-froze the plan by hand). The floor is now
  raised to the minor that ships the replacement of an API the code still
  needs, as it already was for plugin attribute classes:
  `subject_replacement_floor` reads the `lifecycle` catalog of
  `config/deprecations.json` (a function removed at or below the target that
  the code still calls, also fully qualified, or its new `replacement_class`
  the code already uses, also through a group use; comments, strings,
  methods, declarations and a call only a `DeprecationHelper` fallback makes
  do not count), so the plan, `core-strategy.sh` and a kept range all say
  `^10.2 || ^11` and why. The catalog gains
  `format_size()`, verified in core source.
- No `DeprecationHelper` call is written for a range that admits a core older
  than 10.1.3, where that class does not exist. A plan whose `rector.bc` is off
  left drupal-rector's own default in place, which wraps every change newer
  than 10.1.0 in a `DeprecationHelper::backwardsCompatibleCall()`: a
  `^10 || ^11` port then fatals on 10.0 to 10.1.2, and the model had to revert
  the wrappers by hand. `rector.php` now turns drupal-rector's backwards
  compatibility off there (ADR 0017 item 2's "off"; ADR 0019 is amended), and
  an untouched render picks the change up on its next run. The `fix` policy for
  soft deprecations also compares the lowest core with 10.1.3, to the patch,
  before it guards a call (a `^10.1 || ^11` range now defers), and the fix
  text of the `getOriginal()` check says 10.1.3 instead of 10.1.
- A removed function that only the fallback of a `DeprecationHelper` call
  calls no longer blocks a port. On the target, PHPStan reports
  `Function format_size not found.` for the deprecated callable that runs only
  on an older core, and drupilot counted it as a blocking deprecation.
  `run-phpstan.sh --json` now marks such a message (`drupilot_guard`, from the
  `php_bc_fallback_calls` scan) when every call of that function on its line
  sits in a fallback closure and no more messages name it there than calls
  were found, with their highest version (a trait's messages included), and
  `classify-deprecations.sh` reports it as `guarded`, not blocking, when that
  version is below the target's first core (a call outside the wrapper, or a
  first-class callable passed as the fallback, still blocks). In findings.json
  it is an info finding that never merges with a blocking one, and the
  classifier lists a symbol once per class.
- A digests rule file without `<?php`, or one that `php -l` rejects, no longer
  stops the whole third-party layer. drupal-digests main has had a rule
  without `<?php` since 2026-09-17: PHP reads such a file as inline HTML, its
  class is never declared, and Rector stopped with "Expected an existing class
  name" for every commit with rules (`run-rector.sh` exit 4, the official
  result kept). `run-rector.sh` now leaves out, on its own, such a file whose
  registered class it read, says so, and runs the others
  (`digests_filter.broken` in its `--json`; when none is left, it names the
  upstream commit as the cause). A file that passes both checks and still
  fails when Rector loads it stops the pass as before, and so does one with
  no open tag and no registered class (ADR 0026, amended).
- The port report no longer says "Version bump: n/a" when the final range
  differs from the assessment's. `manifest.sh` copied the assessment's bump
  only when the final `core_version_requirement` was the one it recommended,
  so the optimizedb port (`^8 || ^9` to `^10.2 || ^11`, a major) showed n/a.
  It now recomputes it with `core_version_bump` (shared with
  `recommend_core_target`) from the requirement before the port
  (`assess.json` or the provisional assessment, else the `info.yml` at the
  port's base; unknown: null for a port, as before). A refactor is always a
  major. The manifest golden's bump is now `minor`.
- A translated button label in an adapted test no longer breaks the declared
  floor unseen. The optimizedb tests passed `$this->t('...')` to
  `submitForm()`: green on 11.4 and 10.6, a `TypeError` on the declared floor
  10.2.12. From 10.2.3 core's `WebAssert` declares `strict_types` and hands a
  `TranslatableMarkup` to Mink's `findButton(string)` unchanged; from 10.3.0
  `buttonExists()` casts it; `buttonNotExists()` never does, until 12.0.0
  types its parameter `string` (PHP then converts the label of a test without
  `strict_types`). A new port-safety check, `test-label-markup`
  (`config/port-checks.json`: `strict_from` 10.2.3, `cast_from` 10.3.0,
  `not_exists_typed_from` 12.0.0, verified in core), reports such a
  `submitForm()` label or `buttonExists()` locator in a test while the range
  admits a core of the first window, and a `buttonNotExists()` locator while
  it admits one from 10.2.3 to 11.x: an error when the port added it or when
  its range change made it fail. The test-adaptation skill, the test engineer and `/drupilot-test`
  pass labels as strings, replace a removed `$defaultTheme` with `stark`, turn
  `drupalPostForm()` into `drupalGet()` plus `submitForm()`, and run the check.
  drupilot still runs the suite on the bed's core only.
- A Rector finding in `findings.json` now says how sure its line is. Rector
  names the rules it applied per file, and `normalize-findings.sh` paired every
  rule with every changed hunk, so in a file with several rules and several
  hunks a rule was shown at a line it never touched (the optimizedb
  assessment read `TernaryToNullCoalescingRector` as the `format_size()`
  change). Each Rector finding now carries `attribution`: `hunk` when its rule
  made the change at its line (one rule, or one block of changed lines; Rector
  merges changes a few lines apart into one hunk), `file` when it only changed
  some place of the file. The ids do not change; the findings golden of
  legacy_widgets gains the field.

## [1.0.0] - 2026-10-27

No changes since 1.0.0-rc.1.

## [1.0.0-rc.1] - 2026-10-27

### Added
- **Drupal 12 test-beds** (T-M6-03, ADR 0004). A port to Drupal 12 (a preview, experimental:
  off unless you opt in, outside 1.0's release criteria) now runs end to end instead of
  stopping after its draft plan. `ddev-up.sh` builds the bed from the target's toolchain
  cell:
  - its own test-bed, `<name>-d12`: `/drupilot-setup` and the orchestrator pass the target
    major to `resolve-workspace.sh`, `ddev-up.sh` and `place-subject.sh`, and a `-d11` bed
    is only ever Drupal 11's (CC-17);
  - a DDEV `drupal12` project on the frozen plan's PHP (`php.final`, 8.5), with the plan's
    pre-release core (12.0.0-beta2), else the newest at the data's stability; an explicit
    `DRUPILOT_DRUPAL_TARGET` of that one major is built as it is (`12.0.x-dev`), with the
    data's stability when it has none of its own (`^12.0`);
  - no drush where the cell pins it to `null` (no drush release installs on Drupal 12).
    `run-upgrade-status.sh` then skips with a note, and `install-toolchain.sh
    --with-upgrade-status` does not install upgrade_status;
  - `drupal/core` from source where the cell says `core_install: source`:
    Drupal 12's packaged core leaves out the tests PHPStan and PHPUnit need.
    An existing project only gets a warning.

  `ddev-up.sh` refuses (exit 1, before `ddev config`) a root whose installed core
  is an older major than the target, an explicit `DRUPILOT_DRUPAL_TARGET` that
  does not admit it, and an explicit `DRUPILOT_TARGET_MAJOR` that the root's frozen
  plan does not name; `resolve-workspace.sh` reports `in_place_ok: false` for a site
  older than the target major (a Drupal 11 site for a Drupal 12 preview), and
  `ddev-up.sh` and `place-subject.sh` pass it an explicit `DRUPILOT_TARGET_MAJOR`.
  `/drupilot-setup` persists the target major and the pre-release opt-in once the
  draft plan resolves. A guided `/drupilot --target 12` asks the Pre-release tab
  before it hands the run to the orchestrator, which applies the opt-in (or its
  pre-answer) to every plan call and never asks in an autonomous run.
  `/drupilot-port` shows no Core target tab and runs no Drupal 10 check for a
  preview (the plan decides its range), and treats its core removals as items
  for a person.
- **The tests pass** (T-M6-05, ADR 0032). When the test-bed's PHPUnit no longer
  reads annotations (PHPUnit 12, Drupal 12) and the declared floor's reads
  attributes, the plan's `rector.tests_pass` adds Rector's
  `PHPUnitSetList::ANNOTATIONS_TO_ATTRIBUTES` to `rector.php`, ahead of the
  Drupal sets and only when drupal-rector resolves: its rules convert first, so
  drupal-rector's own (`#[RunTestsInSeparateProcesses]`, `#[TestWith]`) never add
  a second attribute. It converts `@dataProvider`, `@depends`, `@testWith`,
  `@covers`, `@before`, `@test`, `@requires` and the other PHPUnit tags. `@group`
  stays with drupal-rector's rule, which keeps the annotation for a range that
  keeps Drupal 11 (`run-tests.sh` of 11.0 and 11.1 reads only `@group`), so the
  plan skips the set's rule for it (`tests_pass.skip`); that rule's
  `@backupGlobals`, `@backupStaticAttributes`, `@preserveGlobalState`, `@uses` and
  `@testDox` stay annotations. Drupal 11 plans keep `tests_pass: null`, with a
  byte-identical `rector.php`.
- `docs/guides/d12-preview.md` (T-M6-08): how to opt in, what the plan, the
  bed and the port do, and the limits of the preview.
- **The 1.0 scope** (ADR 0033, an amendment of ADR 0000): 1.0.0 is the Drupal 11
  release, before Drupal 12's stable release. The Drupal 12 preview stays
  experimental; official Drupal 12 support comes in 1.1, milestones M7 and M8
  in 1.2, and M9 and M10 (with the Drupal 7 track, amending OD-02) in 1.3. A
  stabilization round, with the essential docs, a lab re-verification and
  `1.0.0-rc.1` with a 3-day soak, comes first.
- `docs/getting-started/install.md`: requirements (Claude Code 2.1.271 or
  later), install, update (`claude plugin update`, the marketplace's
  auto-update), and testing a checkout with `--plugin-dir`.
- `docs/upgrading/0.9-to-1.0.md`: what happens to a project drupilot 0.9 set up
  (its state, its lock, its generated configs, its stale records, the upgrade
  plan), the renamed settings, what is new, and what is experimental in 1.0.
  A lab run checked it on a project set up with 0.9.2: the stale test record,
  the lock kept with its refresh notice, and dry runs of the toolchain, the
  templates and a draft plan.

### Changed
- **`DRUPILOT_FIXPOINT` defaults to `enforce`** (T-M11-06, AR-16). A port or a
  refactor whose fixpoint gate does not converge now exits 3, and the stage is
  not done until the items `fixpoint.json` lists are fixed;
  `DRUPILOT_FIXPOINT=warn` keeps the alphas' behaviour (report and go on). An
  unknown value now falls back to `enforce`, the default. The port and refactor
  prompts, the README and the upgrade page say so.
- **The fixpoint gate accepts a deliberate revert.** A change reverted on
  purpose and logged with `log-decision.sh --kind rector-revert --rule R
  [--file F]` (R is a Rector rule or a codemod's recipe id; without `--file` it
  covers every file) never blocks: `fixpoint.json` lists what it covers under
  `accepted_reverts`, and an entry that covers nothing under
  `accepted_reverts.unmatched`. `log-decision.sh` stores a `--file` inside the
  module relative to it whatever its form (a `./` path, or the
  `web/modules/custom/<name>/...` path the tools print from the Drupal root).
  `no_verdict_tools` names the tools that gave no verdict, and so does the
  gate's message. `schemas/fixpoint.schema.json` gains both
  fields; the port and refactor prompts say how to clear each case.
- **The pipeline's `upgrade` stage runs on a same-major plan** (ADR 0028
  amendment). Rector has no Drupal set there, but its pass applies the PHP
  floor's sets and the compat pass, and the codemods run. The stage was
  skipped (`same-major`), so `/drupilot-port` with the digests layer off left
  those changes to the fixpoint gate (`d11_php_only` never converged). The
  `hops` condition leaves `config/pipeline.json`.
- **README.md and README_es.md describe 1.0**: the upgrade plan, the PHP
  window, the deterministic core and the Drupal 12 preview; the minimum Claude
  Code version; how to update; a Documentation section; and `DRUPILOT_FIXPOINT`
  and `DRUPILOT_LOCK_LOCATION` in the configuration table. The docs site's home
  page links the new pages, and `docs/reference/state.md` marks the records new
  in 1.0 experimental: their shape may still change in a 1.x release.
- **Toolchain cell 12 is verified** (T-M6-02, ADR 0004 amendment), re-verified
  on Drupal 12.0.0-beta2. The pins are unchanged: Rector 2.6.1 (drupal-rector
  1.1.3 still conflicts with Rector 2.6.2 and later), PHPStan 2.2.16, coder
  9.0.1, upgrade_status 5.0.0-alpha3, no drush. The cell gains `core_install:
  source`, a new field of `schemas/toolchain.schema.json`.
- The T=12 plan and template goldens gain `rector.tests_pass` with its skip
  list.
- **post-edit-lint's Phase 1 phpcs report leaves out the unused-use sniffs**,
  as its phpcbf pass already did: a `use` added one edit before its code is
  no longer reported (coder 9, on Drupal 12, reports it as an ERROR; ADR 0004).

### Fixed
- **`release.sh` no longer refuses a release over the plugin directory's
  checks.** `claude plugin validate` 2.1.311 prints the plugin directory's own
  checks after its result (`ICON_MISSING`: the plugin has no icon), which do
  not change the result. `release.sh` counted them as warnings and refused
  `1.0.0-rc.1`. They are now shown and never block; a warning of the result
  itself still refuses the release. The CLI runs with `TERM=dumb` (under
  `TERM=linux` it prints ASCII figures, which the filter did not read), and an
  output with no CLAUDE.md-at-root warning in its result, while that file
  exists, refuses as not understood (`tests/unit/release_validate.sh`).
- **A headless `/drupilot … auto` run no longer stops halfway.** The router ran
  the orchestrator as a background subagent and ended its turn, so a
  `claude -p` session ended and stopped the port (a lab run on autologout). The
  router now waits for the orchestrator, and the orchestrator, the commands
  that delegate, the test engineer and the `test-adaptation` and
  `viability-assessment` skills wait for their subagents and heavy steps
  instead of running them in the background. The router passes the plugin root,
  and the orchestrator runs every script by its absolute path.
- **Scripts find the plugin root when run by a relative path.** The library's
  directory is made absolute when it is sourced (with no fork, so the hooks pay
  nothing for it), so a script started as `cd <plugin> && bash scripts/...` that
  changes directory still finds its templates (`run-rector.sh` looked for
  `/templates/rector.php.tmpl`).
- **Only a converged fixpoint gate leaves `validate` up to date.** `pipeline.sh`
  recorded a gate not converged in warn mode, or run with
  `DRUPILOT_FIXPOINT=off`, as done and up to date, so a later run under
  `enforce` skipped the gate. Such a run is now recorded with the reason
  `fixpoint-not-converged`, `fixpoint-off` or `fixpoint-no-verdict` (no
  output), and the stage is up to date only while `fixpoint.json` says
  converged.
- **The full-refactor skill stops on a failed fixpoint gate.** Under `enforce`
  an exit 3 means the refactor is not done, and no report is rendered before
  the gate passes; its Definition of done lists the gate.
- **The unit gate no longer times out on the jq 1.6 CI leg.** The per-test
  timeout of `scripts/dev/unit.sh` is now 600 s by default (it was 300 s).
  `core_strategy_view` takes about 200 s in a `debian:12-slim` container on a
  developer machine, and it ran past 300 s on a CI runner.
- **`ddev-up.sh` configures the PHP the plan targets.** Without `--php` it read
  `DRUPILOT_PHP_TARGET` only, so a loose subject's test-bed got 8.3 when the
  answered PHP target was persisted after the bed existed. It now takes an
  explicit `DRUPILOT_PHP_TARGET` (also from the bed's `.drupilot.json`), else
  the frozen plan's `php.final`, else the target's default, and re-running it
  from the original checkout no longer aligns a bed down to 8.3.
- **`install-toolchain.sh` never reuses a lock recorded for another cell.** A
  cell 11 lock on a root rebuilt on Drupal 12 counted as a complete set, so its
  pins (coder 8.3, core-dev 11) were installed and Composer failed. A fresh
  resolve now asks for the coder major of the cell (`^9.0` on Drupal 12, where
  `drupal/core-dev` requires it) unless `DRUPILOT_CODER_CONSTRAINT` is set.

## [1.0.0-alpha.6] - 2026-10-18

### Added
- **The core-removals scanner** (T-M6-04, 04-R14, ADR 0031).
  `scripts/analysis/scan-removals.sh [--subject DIR] [--target N] [--source S]
  [--range C] [--root DIR] [--offline] [--json]` reports what a module or theme
  still takes from Drupal core that a major in (S, T] removes. It is driven by
  `config/targets/<N>.json` `removed_extensions` and `removed_libraries`.
  - Detectors:
    - `dependency-removed`: a `drupal:NAME` or bare `NAME` in a
      `dependencies:`/`install:` list (`PROJECT:NAME` already names a contrib
      project);
    - `migrate-drupal-usage`: a dependency on `migrate_drupal` or
      `migrate_drupal_ui`, or code that names their namespace;
    - `base-theme-removed`;
    - `library-removed`: a list item or a key in a `*.info.yml` or
      `*.libraries.yml`, or a quoted name in PHP or Twig;
    - `namespace-move`: an announced note, never a hard break.
  - Each finding has an action: `rewrite`, `blocked`, `verify`,
    `composer-required`, `decision`, `hard-break` or `note`.
    - A removed module with a contrib replacement is checked against
      drupal.org's release feed (H8). The release must be published, not a
      `-dev` branch, stable (any release in a preview), and admit every
      verified core minor of the declared range.
    - The feed is cached for a day. In deterministic mode the answer is frozen
      in the root's lock per project and declared range (`.replacements`);
      `lock-sync.sh --refresh` drops it.
- **Core removals in the plan, the findings and the assessment** (ADR 0031).
  - The upgrade plan's `core_removals` and `hard_breaks` are now filled from
    an offline scan, so the plan stays network-free.
  - `extract.sh` keeps the scan as the raw tool `removals`.
    `normalize-findings.sh` makes `class: removal` findings with the rule
    `removal:<detector>:<action>`.
  - `classify.sh` sends each error or warning finding to `human`, with the
    reason `base-theme-removed`, `removed-from-core`,
    `removed-dependency-no-release`, `removed-dependency-unverified` or
    `removed-dependency-replaceable`. The info findings (`composer-required`,
    `note`) are `deferred`.
  - `assess.sh` counts the removal hard breaks in the rubric's `hard_breaks`
    (a removed jQuery UI library once, under `jquery_ui`) and a dependency no
    release covers in `blocking_deps`. It adds
    `core_removals` to `assess.json` and a "Core removals" section to
    `viability-report.md`.
  - `port-summary.sh` blocks a ported subject while a blocking removal item is
    open and its file unchanged (blocker source `core-removals`; a stale one is
    warned about), and `make-issue.sh` lists each open item as a remaining
    task.
- **The pre-release opt-in tab** (T-M6-07, CC-15).
  - `/drupilot-setup` asks `ALLOW_PRERELEASE` ("Pre-release": `no`, the
    default, or `yes`) only when the target major is a pre-release (Drupal 12)
    without `DRUPILOT_ALLOW_PRERELEASE=true`. It never asks in an autonomous
    run, where the plan's refusal stops the run with nothing written.
  - It can be pre-answered with `DRUPILOT_CHOICE_ALLOW_PRERELEASE`. The
    refusal `prerelease-not-opted-in` now names the tab.
  - The `/drupilot` router accepts `--target N` and passes it to the setup.
  - The draft plan's core removals are reported as the Drupal 12 readiness
    preview.
- The `d11_for_d12` fixture (T-M6-01): a Drupal 11 module with annotations in
  its tests, a Claro sub-theme, a `ConstraintValidator`, a
  `core/internal.backbone` and a `core/js-cookie` dependency, a `contact`
  dependency and a `migrate_drupal` source plugin. Its goldens are
  `tests/golden/removals/` and the `d11_for_d12.t12-preview` plan and
  templates.

### Changed
- Every upgrade plan carries `core_removals` and `hard_breaks` (`[]` where
  `null` was). The T=11 plan goldens change that way, and so do the template
  goldens, through `phpstan.neon`'s `tmpDir`, which the plan hash keys. Every
  assess golden gains `core_removals: []`. The D10→D11 patch does not change
  (H10).
- The router eval accepts consecutive allowed tab insertions before the 0.9
  tab they name (`ALLOW_PRERELEASE` after `TARGET_MAJOR`, both before
  `PHP_TARGET`).
- **Version data refreshed to Drupal 12.0.0-beta2** (2026-10-14, from the
  release feed; `scripts/dev/refresh-data.sh`).
  - The newest patch of each minor: 10.6.19, 11.3.19, 11.4.10 and
    12.0.0-beta2. A new plan's Drupal 11 test-bed core is therefore 11.4.10,
    and a Drupal 12 preview's is 12.0.0-beta2.
  - The beta2 release notes and the core tree add `navigation_top_bar` to the
    Drupal 12 removals. It is a navigation submodule, obsolete since 11.2.0,
    removed in 12.0.0-beta2 (#3627057) with no replacement: a hard break for a
    module that depends on it.
  - The beta1 release notes changed on 2026-10-14; their removal list and
    update floor are unchanged.
  - The existing goldens stay pinned to their data snapshots.

## [1.0.0-alpha.5] - 2026-10-18

### Added
- **PHPCompatibility over the PHP window** (T-M5-05, ADR 0003).
  `scripts/analysis/run-phpcompat.sh --subject DIR [--test-version L-U]
  [--no-install] [--json]` runs a separate PHPCS with `testVersion` from the
  plan's floor to the window's top, plus the Symfony polyfill ruleset of each
  polyfill every core of the range ships (when the tree has one).
  - It installs its own Composer tree, `<root>/.drupilot/phpcompat`, on first
    use: the exact `phpcompat` pins of `config/toolchain-reference.json`
    (php-compatibility 10.0.0-alpha2 on PHPCS 4.0.4), recorded in the root's
    lock (`.phpcompat`).
  - It never reads or changes the project's own ruleset and never runs
    phpcbf.
  - Its status is `ok`, `degraded` or `skipped`, and it always exits 0.
    `degraded` covers a failed install, a crash, a timeout, no JSON report or
    an `Internal.Exception`; `detect-php-floor.sh`'s scan is then the
    fallback. `skipped` covers an empty window, a module with no PHP-bearing
    file, a DDEV project that cannot start, or no PHP on a root without DDEV
    (where it runs on the host with the host's composer).
  - PHPCS gets the module's own files (`--file-list`, found as
    `php-target.sh` finds them: `vendor/`, `node_modules/` and `.git/` pruned
    by name, a symlinked module followed), and PHPCS's own `Internal.*`
    messages are dropped.
  - Each finding is classed `floor` (a `New*` sniff), `removed` or
    `deprecated`, and is
    `covered` when a `config/php/rules.json` row already handles it: Rector
    fixes or denies the row, or `php-target.sh` reports it.
- `config/php/rules.json` rows list their PHPCompatibility sources
  (`phpcompat`, from the ADR 0003 spike; schema updated).
- **The php stage runs it on every extraction.**
  - Uncovered findings become non-blocking `human` items:
    `fix-needs-php-above-floor`, `removed-in-target-php`, or the new reason
    `deprecated-in-php-window`.
  - A `Syntax` report is dropped as the property-hooks false positive when
    every `php -l` leg ran and compiled the file and the legs reach both ends
    of PHPCompatibility's `testVersion`; otherwise it stays, non-blocking.
  - `findings.json` gains the `phpcompat` tool verdict: `ok`, `partial` when
    it degraded, or `skipped`.
  - `port-report.md`'s PHP window section says it ran an alpha, with its
    `testVersion` and counts, or why it degraded.
  - `/drupilot-clean --level vendor` also removes the tree's `vendor/`, and
    `--level workspace` never copies the tree into the developer's origin.
  - A recipe never claims a PHPCompatibility finding by its message, as for
    the other PHP-window findings.
  - The raw report has a schema (`schemas/phpcompat.schema.json`), and the
    php_window goldens are validated against it.
- ADR 0003 records how T-M5-05 implemented it: the `.phpcompat` lock key,
  `testVersion` L-U, the skipped subjects, the coverage rule and host roots.
- **The end-to-end port in CI** (T-M4-14). `.github/workflows/e2e.yml`
  installs DDEV on an Ubuntu runner with `ddev/github-action-setup-ddev`, at
  the DDEV version the golden was recorded with, and runs the new developer
  script `scripts/dev/e2e.sh [--work DIR] [--name NAME] [--keep]`.
  - The script builds a test-bed and ports `tests/fixtures/legacy_widgets` with
    the scripted R-LAB-8 sequence of its golden's README. No model runs, so the
    AI lane is empty.
  - It byte-compares the `make-patch.sh --local` patch with
    `tests/fixtures/legacy_widgets.golden/golden/port-to-drupal-11.patch`, and
    exits 3 with the diff when they differ.
  - The workflow runs nightly and on demand once it is on the default branch,
    and before that on an integration pull request labelled `e2e`. It keeps the
    log and the patch as an artifact.

## [1.0.0-alpha.4] - 2026-10-17

### Added
- **The Rector rule audit** (T-M5-03, AR-11, ADR 0030).
  `scripts/analysis/rector-rule-audit.sh --root DIR [--refresh] [--json]`
  reflects the PHP sets of the Rector installed in the test-bed, through the
  staged helper `scripts/php/rule-audit.php`. For each rule it lists the sets,
  the PHP Rector needs before it runs the rule, the polyfill package and the
  Rector interfaces. The result is kept in the root's lock
  (`.rector_rule_audit`) per Rector version, so two runs print the same bytes.
  Its `missing` list names the `config/php/rules.json` rows that the installed
  Rector's PHP sets do not register.
- **The plan carries the compat rules and the polyfills** (T-M5-04, ADR 0030).
  - `rector.compat_rules` lists the compat rows that are safe for Drupal,
    deprecated up to the top of the window, and above the floor's level set
    (`php_compat_pass_rules`). The top of the window is the higher of P and the
    highest PHP a core of the range supports.
  - `rector.polyfills` lists the `symfony/polyfill-phpXY` packages every core
    of the range ships (`core_range_polyfills`).
  - A plan frozen before these fields computes them when it is read.

### Changed
- **`rector-compat.php` is generated** (template 2).
  - Its rules are the plan's, minus those the installed Rector lacks or its
    floor level set already runs.
  - Its `withPhpVersion()` is the highest audited minimum PHP of those rules.
  - Its skip list is the plan's.
  - The compat pass runs whenever that list is not empty, no longer only when
    the floor is below 8.4.
  - With the default `^10 || ^11` plan the plan lists nine rules instead of
    one: besides the implicitly nullable parameter, the 8.2 to 8.5 deprecation
    fixes whose output runs on the floor (`"${var}"`, the CSV escape argument,
    backticks, `case x;`, `array_key_exists(null, ...)`, a `null`
    `__debugInfo()`, `chr()` out of range, `setAccessible()`). On a test-bed
    with the rule audit the pass lists eight: Rector's `PHP_81` set, which the
    main pass runs, already holds the `setAccessible()` fix.
- **`rector.php` gets the polyfills explicitly** (template 6).
  - `polyfillPackages()` receives the plan's list, so Rector's polyfill rules
    follow the declared range, never the test-bed's `composer.json`.
  - With `^10 || ^11` the list is empty, so those rules stay off.
  - From `^11.2` on, `polyfill-php84` lets the `foreach` → `array_find()` family
    run below PHP 8.4.
- `php_rule_class`: a compat row that is safe for Drupal, in the window, and
  whose fix runs on the floor is `apply-compat`, run by the level set or else
  by the compat pass. It was `report-only` when the rule was not in the old
  one-rule list. `RECTOR_COMPAT_RULES` and `RECTOR_COMPAT_FROM_PHP` are gone;
  `rector_compat_needed` takes the compat list.
- **`config/php/rules.json`**:
  - `OrdSingleByteRector` is no longer `drupal_safe`. It rewrites `ord($s)` to
    `ord($s[0])`, and on an empty string that raises a warning on every PHP, where
    `ord('')` was silent before 8.5 (checked in the lab on 8.2, 8.4 and 8.5).
    It is never applied, and is reported when the target is PHP 8.5.
  - `RemoveGetClassGetParentClassNoArgsRector` is no longer `drupal_safe`.
    It rewrites `get_parent_class()` to `parent::class` without checking that a
    parent exists, which is a fatal error in a class with no parent (checked in
    the lab). It is reported and skipped by both passes.
  - New `deny` row for `DeprecatedAnnotationToDeprecatedAttributeRector`. It
    turns `@deprecated` into `#[\Deprecated]`, which from PHP 8.4 makes every use
    emit a native deprecation on top of Drupal's `@trigger_error()`. Drupal core
    uses no `#[\Deprecated]`.
- The goldens of the plans and the templates move to a new data snapshot. The
  0.9 baseline allows the new `rector.php` and `phpstan.neon` renders.

- The compat pass's top of the window is read leg by leg
  (`range_php_ceiling`): a leg the version data does not hold, such as `^9.5`
  in `^9.5 || ^10 || ^11`, no longer hides the others' PHP 8.4 and 8.5 fixes.
- A frozen plan's skip list gets today's skips next to its own: the data's deny
  list is a floor no frozen plan lowers, so a plan frozen before a rule was found
  unsafe, or before its polyfills were opened, never runs it.
- `/drupilot-status` shows the rule audit in the lock as its version and rule
  count.

### Fixed
- `detect-php-floor.sh` counted a function named in a comment or a string as a
  call: a docblock naming `array_find()` raised the floor to 8.4. Every function
  row (8.2 to 8.5) now reads calls in the code only, the same blanked copy as the
  8.5 syntax row, and every signal in a file whose path holds `:` keeps its line.

## [1.0.0-alpha.3] - 2026-10-17

### Added
- **Core polyfills are version data** (T-M5-08, ADR 0029).
  `config/targets/<major>.json` `minors[].polyfills` lists the
  `symfony/polyfill-phpXY` packages every release of the minor requires.
  `scripts/dev/refresh-data.sh` derives it from Packagist's `drupal/core`
  metadata, through p2's minified inheritance. `config/php/polyfills.json`
  lists the functions each package defines unconditionally, with their sources
  (`schemas/php-polyfills.schema.json`; the `data` gate checks every named
  package is described).
- `core_range_polyfills C` (`scripts/lib/plan.sh`): the packages every core
  minor of a range provides, either required or native at the minor's minimum
  PHP, and their functions. For example, none for `^10.3 || ^11`, and
  `polyfill-php84` from `^11.2`.
- **`detect-php-floor.sh --range C`**: a function every core of C provides
  through a polyfill keeps its signal, marked `polyfilled`, but no longer raises
  the floor. `upgrade-path.sh` computes the PHP floor L with the range it
  decided. Without `--range`, the output keeps its 0.9 shape.
- **`detect-php-floor.sh` knows PHP 8.5**, from php.net's migration85 pages:
  the pipe operator and the `(void)` cast, searched in the code only
  (`php_code_lines`: a regex, a string or a comment is no signal),
  `array_first()` / `array_last()` and `get_error_handler()` /
  `get_exception_handler()`. The 8.5 attributes are no signal: an older PHP
  ignores them.
- **`detect-php-floor.sh` reads calls only**: a method call, a static call or
  a function's own definition no longer counts, and a function the module
  defines itself as a global function (in its code, in a file with no
  namespace) is provided. `core-strategy.sh` judges the floor with the
  polyfills of the range it recommends, as the plan does.
- **The test legs run** (T-M5-11, AR-06, CC-14). `run-phpunit.sh --leg
  PHP_LOW` runs the Unit and Kernel groups again on the window's lowest PHP the
  bed core supports, the plan's `test_matrix` `PHP_LOW` leg, through that PHP's
  binary in the DDEV web container (`/usr/bin/phpX.Y`, no restart).
  - `last-test.json` keeps each leg's own verdict under `legs` (`CURRENT`,
    `PHP_LOW`; `schemas/last-test.schema.json`).
  - The top-level `preservation` is the stronger of the two legs', with the
    0.9 values only, and a red one makes `status` `failed`. A `PHP_LOW`
    failure is classified against the baseline like any other, while a
    blocked, stale or narrowed leg counts as `verified-partial` at most.
  - The leg is recorded only over a `CURRENT` run of the same sources. A
    `CURRENT` run keeps it, marked `stale` on other sources, while the plan
    has the leg.
  - A PHP that cannot load the bed's vendor tree blocks the leg.
  - `/drupilot-test`, the test-engineer agent and `port-report.md` show the
    legs.
- **`/drupilot-port --php X.Y`** (T-M5-09). The setup froze the PHP target.
  The port checks X.Y against the frozen plan's `php.final`, and a mismatch,
  or no frozen plan, stops it and sends the developer to
  `/drupilot-setup --php X.Y`.

### Changed
- **The `php-target-tuning` skill is a view over the plan** (T-M5-10). It reads
  the PHP window from the plan block and the support facts from the helpers,
  with no version tables of its own. It also covers the php stage and the
  polyfills.
- `config/targets/{10,11,12}.json`: every minor gains `polyfills`. The
  goldens keep their data snapshots: none of their outputs depends on the
  polyfills, since a snapshot without `php/polyfills.json` gives the empty,
  conservative intersection.

### Fixed
- `detect-php-floor.sh`: `mb_str_pad()` is a PHP 8.3 function (php.net), not
  8.4; `fpow()`, `mb_ucfirst()` and `mb_lcfirst()` (PHP 8.4) were missing.

## [1.0.0-alpha.2] - 2026-10-12

### Added
- **The PHP window is checked** (M5: T-M5-02, T-M5-06, T-M5-07). The stage
  `php` of `scripts/ai/pipeline.sh` is no longer a placeholder: it extracts
  again with two PHP-window tools, normalizes and classifies, and fails when a
  PHP-window finding is in no worklist item. It runs on every plan, a
  same-major one included.
  - `php_rule_class ROW L P` and `php_rules_classified L P`
    (`scripts/lib/plan.sh`): every `config/php/rules.json` row in exactly one
    class for the window [L..P]: `deny`, `removed-blocking`,
    `apply-modernize`, `apply-compat`, `report-only` or `not-applicable`.
  - `scripts/analysis/php-target.sh --subject DIR [--floor X.Y] [--target
    X.Y] --json`: the module's PHP files searched for the `removed-blocking`
    and `report-only` constructs still in the code (`each()`,
    `create_function()`, `mysql_*`, `ereg*`, the old cast names,
    `PDO::MYSQL_ATTR_*`, `strftime()`, ...), the rows without a pattern
    listed as `unsearched`; only the code is searched (`php_code_lines` in
    `scripts/lib/php-scan.sh` blanks comments, string contents, heredocs and
    inline HTML, the line numbers kept), a row's `exclude` and `vendor/` left
    out; the bounds from the module's own frozen plan.
  - `scripts/analysis/php-lint-window.sh --subject DIR [--window "X.Y ..."]
    --json`: `php -l` on every PHP minor of the window, each in a throwaway
    official `php:X.Y-cli` container (the image of `config/php/versions.json`,
    the tree streamed in, no network): a leg per minor, the compiler's errors
    and deprecations per file; skipped without a Docker daemon. The shared
    mechanism is `php_lint_docker` / `php_cli_image`
    (`scripts/lib/toolchain.sh`), which `verify-core-matrix.sh` now uses for
    its floor lint too.
  - `extract.sh` runs both as the tools `php-target` and `php-lint`;
    `normalize-findings.sh` turns them into findings of class `php-target`
    (rules `php-removed:<id>`, `php-report:<id>`, `php-manual:<id>`,
    `php-floor:X.Y`, `php-removed-syntax:X.Y`, `php-lint:X.Y`) and records
    their verdicts (only when the raw index names them, so an older raw set
    reads as before); `classify.sh` puts them in the `human` lane with the
    reason `removed-in-target-php`, `does-not-compile`,
    `fix-needs-php-above-floor` (the fix needs a PHP above the floor) or
    `deprecated-no-rule` (the fix runs on the floor, but no rule makes it).
  - `manifest.sh` records `php_window` (the bounds, the legs, the
    compile-time deprecations, the items); `port-report.md` has a **PHP
    window** section; `make-issue.sh --subject` adds a remaining task per
    open item; `port-summary.sh` reports a `php-target` blocker, and
    `--strict` exits 3, while an open blocking item of the window remains and
    its file is the one it was found in (`file_hash` on the item;
    `worklist_fresh`, `php_window_items` in `scripts/lib/canon.sh`). A
    PHP-window finding takes a recipe only by its exact rule.
- **The `php_window` fixture** and the completed `d11_php_only` fixture
  (T-M5-01), with the goldens `tests/golden/php-window/` (the scans of both
  windows of the plan) and the lab recordings of their `php -l` legs
  (`tests/fixtures/{php_window,d11_php_only}.golden/`);
  `tests/unit/php_window_golden.sh` takes `d11_php_only` through
  normalize, classify and `port-summary --strict` (exit 3) without Docker.
- **`docs/concepts/php-and-core-target.md`**: the PHP window, the rule
  classes, the php stage and where its items show.

### Changed
- `config/php/rules.json`: the `report-only` rows carry a `detect` pattern,
  and the patterns of PHP function and cast names match regardless of case
  (`ere-i:`, `schemas/php-rules.schema.json`); a class instantiated with
  `new` is not a call of the removed function of the same name.
- `php_rule_class` counts a compat row as `apply-compat` only when a pass
  runs its rule: the main pass's level set at L, or the compat pass
  (`RECTOR_COMPAT_RULES` in `scripts/lib/toolchain.sh`); the other compat
  rows of the window are `report-only`. The level set is the one the main
  pass runs at L (`rector_php_set_arg`: php84 for an unconfirmed 8.5 floor).
- `pipeline.sh`: a stage that runs (done) also runs the stages after it in
  the same invocation, so a re-run php stage refreshes the manifest and the
  report.
- The version data changed (the patterns above and the `output_min_php`
  values of Fixed): the data snapshot `ae3ca627…` is vendored, and the
  goldens `plans`, `templates`, `core-strategy` and `detect-source` are
  pinned to it and re-recorded. Outside `d11_php_only`, only the plans'
  `data_hash` and the PHPStan cache directory derived from the plan hash
  changed.
- `tests/fixtures/d11_php_only` declares `^11.3` and has an implicitly
  nullable parameter and an `each()` call; its rows of the goldens above are
  re-recorded.
- `/drupilot-port` tells the developer about the blocking PHP-window items
  and never rewrites a removed construct on its own.

### Fixed
- `config/php/rules.json`: `p85-http-response-header` had no
  `output_min_php`; its replacement `http_get_last_response_headers()` is
  PHP 8.4 or later, as is the `Pdo\Mysql` class `p85-pdo-mysql-constants`
  points to (both read on php.net, sources added). Below a floor of 8.4 the
  fix of either needs a higher PHP.

## [1.0.0-alpha.1] - 2026-10-12

### Added
- **The canonical-artifact helpers** (`scripts/lib/canon.sh`, AR-13,
  T-M4-02), the base of the deterministic pipeline:
  - `canon_json [ROOT]`: keys sorted, two-space indent, LF line endings, a
    CRLF inside a string made LF, the runner paths stripped;
  - `relpath_strip_runner [ROOT]`: removes the container's `/var/www/html/`
    and the host's root (as given and its physical path, also JSON-escaped),
    so the same tree gives the same root-relative paths on the host and in
    DDEV; it gives the M1 raw goldens back byte for byte;
  - `file_hash` (LF-normalized), `finding_norm_message` and `canon_jq_defs`
    (the message part of a finding id: runner paths, "on line N" and
    whitespace noise dropped);
  - `worklist_get` / `worklist_set`: `worklist.json` in the subject's state
    dir, written atomically in its canonical form.
- **`docs/concepts/upgrade-paths.md`**: the upgrade plan for users. It covers
  the three axes (source, target, PHP), the hops, the core-range strategies,
  the draft and final phases, refusals, `plan show` and the names.
- **The `hard-rules` gate** (alias `no-version-literals`, T-M3-12) greps the
  scripts, the PHP templates (comment lines skipped) and the prompts for the
  hard rules:
  - H2: `SleepToSerialize`/`WakeupToUnserialize` outside a skip list;
  - H3: `withComposerBased(`;
  - H5: a drupal.org docs or project releases URL (the HTML pages);
  - H6: a hard-coded "Drupal 12 stable";
  - H7: a three-major range literal in code;
  - H9: a `drush migrate:import`;
  - the forbidden `Drupal10SetList::DRUPAL_10` aggregate;
  - a `drupalNN` DDEV-type literal outside `scripts/lib/plan.sh`;
  - H4: exactly as many version-literal lines per script as recorded, a
    ratchet that only goes down.

  Reasoned exceptions live in `tests/contract/hard-rules-allow.txt`. The
  prompts that still described the `DRUPAL_10` aggregate or a `drupal11` DDEV
  type now describe the plan's per-minor sets and `target_ddev_type`.
- **The `scripts` gate** (AR-22) checks every script but `scripts/dev/`. Each
  sources `common.sh` at its depth, answers `--help` with exit 0 and a Usage
  section, and refuses an unknown flag with exit 1. The probe is
  `--drupilot-no-such-flag --help`, so no script body runs. The 28 scripts of
  0.9 that skip an unknown flag keep their frozen CLI; every new one refuses
  it. AR-22's `--json` check stays with the smoke tests.
- **`scripts/drupilot.sh plan show`** (T-M3-13; the headless dispatcher of
  AR-22, which answers only this verb until M10) prints the "drupilot plan"
  block: the subject's frozen upgrade plan, else a draft.
  - The commands with load-time spans, and the `minimal-port`,
    `php-target-tuning`, `viability-assessment`, `full-refactor` and
    `ddev-environment` skills, render it at load time.
  - Every prompt with a `` !` `` span carries the fixed fallback line
    (`prompt_bang_fallback.sh`).
- **`DRUPILOT_TARGET_MAJOR` and `DRUPILOT_DRUPAL_TARGET` agree** (T-M3-06,
  X12 as ADR 0021 narrows it):
  - `DRUPILOT_DRUPAL_TARGET` is still the test-bed's core constraint, and the
    highest major it admits names the target major (`^12` → 12,
    `>=11 <12` → 11);
  - a constraint that admits two or more majors (e.g. `^10.3 || ^11`) is also
    the declared core range `upgrade-path.sh` uses (strategy `explicit`),
    unless `DRUPILOT_CORE_TARGET_STRATEGY` is set too. `/drupilot-port` then
    asks no core-target question and keeps that range in the final plan;
  - a one-major value (`^11.2`, `~11.2.0`, `11.x-dev`) only pins the test-bed,
    as in 0.9;
  - with only `DRUPILOT_TARGET_MAJOR` set, the test-bed's core constraint is
    `^<major>`.

  With neither set, 0.9's `11` and `^11`.
- **The target major names drupilot's outputs** (T-M3-08, CC-16, CC-17,
  09-R10). For Drupal 11 every name is the 0.9 one, byte for byte:
  - the patch description `port-to-drupal-<T>` (`<module>-port-to-drupal-<T>.patch`
    and its issue-comment and `-repo.patch` forms);
  - the issue-fork branch `<issue>-port-to-drupal-<T>`;
  - a loose subject's test-bed `<name>-d<T>`;
  - the DDEV project type (`config/targets/<T>.json` `.ddev_type`).

  `resolve-workspace.sh --target N` names the test-bed for another major, and
  a bed drupilot 0.9 named `-d11` is still found. The exclusion globs
  (`make-patch.sh`, `git_local_exclude`, `origin-hygiene.sh`, the managed
  `.gitignore` block) cover every target's patches as well as the 0.9 ones,
  so an old patch left in a tree never leaks into a new one.
- **`docs/reference/deprecations-of-drupilot.md`** lists every renamed setting,
  value, field and flag of drupilot (every `config/migrations.json` row; a unit
  test keeps the two in step). The `version` gate also checks the
  `value_aliases` rows.
- **The commands plan before they act** (T-M3-15): `/drupilot-setup` asks
  the new **Target major** tab (`TARGET_MAJOR`: Drupal 11 by default, 12 only as
  a preview with `DRUPILOT_ALLOW_PRERELEASE=true`; `--target N` wins) before the
  PHP target, then freezes the draft upgrade plan in the root's lock
  (`upgrade-path.sh --phase draft --freeze`), persisting both answers only once
  it resolves (into a loose subject's test-bed right after it is created); a
  refusal re-asks the tabs, overriding the value that led to it; a target other
  than 11 stops after the plan, persisting nothing, until T-M3-08; and once the
  toolchain is installed the draft is resolved again, so it re-plans on the
  core the test-bed really runs. The Target major tab shows only when a
  pre-release may be chosen (`DRUPILOT_ALLOW_PRERELEASE=true`); the PHP default
  is the target's own. `/drupilot-port` freezes the final plan with
  the core-target answer and applies the plan's `range.constraint` and
  `php.require_php` (`plan_get`), so core-strategy only shows each option's
  consequences (and refuses a final plan for a target other than 11); the
  orchestrator checks rule D7-AUTO before any stage of an autonomous run and
  freezes the draft and final plans as the commands do. The router
  eval allows a new tab only as `tab-sequence.json` `allowed_insertions` lists
  it (TARGET_MAJOR right before PHP_TARGET).
- **core-strategy is checked as a view of the plan's decision** (T-M3-05,
  CC-11, CC-36): `tests/unit/core_strategy_view.sh` resolves every fixture
  and monorepo module with each strategy through both `core-strategy.sh` and
  `upgrade-path.sh` and requires the same range and resolved strategy, and
  `keep_current.sh` pins the keep-current outcome in both
  (`keep_current_alias`).
- **`sigpipe` gate** in `scripts/dev/check.sh` and **`grep_q`** in
  `scripts/lib/core.sh`: no pipeline in `scripts/` or `hooks/` may end in a
  consumer that stops reading early (`| head`, `| grep -q` / `-m` / `-l`, an
  `| awk` exit); `grep_q` answers like `grep -q` but reads its whole input.
- **`DRUPILOT_TARGET_MAJOR`** (default `11` for all of 1.0.x) and
  **`DRUPILOT_ALLOW_PRERELEASE`** (default `false`), the target Drupal major and
  the opt-in for a major with no stable release yet (T-M3-06), with
  `resolve_target_major`, `resolve_php_target_for` (P from the target's data
  default unless one is set) and `config_get_explicit`. The upgrade plan
  reads them.
- **`scripts/lib/canon.sh`**: `canon_json_hashable`, `json_hash` and
  `sha256_hex`, the canonical form an upgrade plan is hashed in (AR-13).
- **The upgrade-plan building blocks** in `scripts/lib/plan.sh` (T-M3-03,
  AR-04/AR-06, ADR 0017): `plan_target_block` (the target, its bed core and
  the pre-release opt-in), `plan_hops` / `plan_detectors` over
  `paths/graph.json`, `rector_sets_for_plan` (per-minor sets up to the bed,
  breaking sets by the floor, `always_sets`, reflection from a bed's
  drupal-rector, skipped sets recorded with a reason), `plan_rector_skip`,
  `plan_rector_bc`, `plan_php_block`, `plan_test_matrix`, `plan_ci_flags`,
  `plan_assert` (the plan's assertions, never fixed silently) and
  `version_data_hash`; in `scripts/lib/strategy.sh`,
  `core_requirement_minors`, `core_requirement_lowest` and
  `core_requirement_majors` (which core minors, lowest version and majors a
  `core_version_requirement` admits, read as composer/semver reads it and
  checked against its answers). The resolver CLI that assembles them comes
  next.
- **`scripts/analysis/upgrade-path.sh`**, the upgrade-plan resolver (T-M3-01,
  T-M3-03, AR-06, ADR 0017): from the subject (`detect-source.sh`, static in
  the draft phase, with the analyzer signal in the final one), the target
  major, the PHP target, the strategy (the 0.9 names as aliases) or an
  explicit `--range`, the version data and the root's lock, it prints the
  plan (`--json`) or refuses with exit 2 and the choices that resolve it; a
  Drupal 7 source in an autonomous run is refused before anything is written
  (`d7-auto`). It writes nothing. Its goldens are `tests/golden/plans/`.
  The root's `.drupilot.json` and lock are found from the subject's logical
  path (a symlink placement included), never from the cwd; `plan_assert`
  gains `range-excludes-bed` (a range that does not admit the bed core).
- **The upgrade plan is frozen in the lock** (T-M3-04, ADR 0018):
  `upgrade-path.sh --freeze` writes `upgrade_plan`, `upgrade_plan_hash`,
  `upgrade_plan_phase` and `data_hash` to the Drupal root's lock in one write,
  only after a successful resolution; in deterministic mode a later run
  reuses the frozen plan while the request matches, and a final plan may
  only add hops or raise F over it (`final-changes-frozen`). Readers use
  `plan_get JQPATH [ROOT]` / `plan_frozen [ROOT]` (`scripts/lib/plan.sh`)
  and `lock_path` (`scripts/lib/lock.sh`), which create nothing;
  `lock_merge_json` merges several keys in one atomic write and never gives
  a 0.9 lock a schema (nor overwrites a lock that is not one JSON object).
  A data refresh never makes the frozen plan stale (a default P, the bed core
  and the toolchain cell stay the frozen ones), and a loose subject's draft
  freezes under the test-bed root it will have (`--root` of a path that does
  not exist yet). `schemas/lock.schema.json` describes the new keys.
- The `jq-compat` gate also rejects a jq keyword used as a `def` parameter
  (jq 1.6 refuses `def c($label)`).
- **`schemas/upgrade-plan.schema.json`** with an example plan
  (`schemas/examples/upgrade-plan.example.json`), checked by the `schemas`
  gate; the target major and bed core, the PHP floor and final, the range,
  the hops and the toolchain cell are marked as what the hard gates read.
- **ADR 0017**: what the upgrade-plan resolver decides where AR-04/AR-06 are
  silent.
- **Unit goldens pinned to a data snapshot**: `golden.sh` also checks every
  `tests/golden/<name>/` holding a `golden.json`, and the unit tests
  regenerate them against the snapshot it pins (`detect-source`, and the
  168-case `core-strategy` matrix).
- **`scripts/analysis/detect-source.sh`** (T-M3-02, AR-05): the source era
  S of a module or theme, the oldest Drupal major whose APIs it still uses,
  with its track (`d7-assisted` for Drupal 7), a confidence and the evidence:
  a Drupal 7 `.info`, a `core: 8.x` `.info.yml`, the declared constraint, the
  SimpleTest and Drupal 7 test APIs (the `config/paths/eras.json` signals,
  which gain JavascriptTestBase) and, with `--full --phpstan FILE`,
  PHPStan's "removed from drupal:X", which only lowers S. S is the minimum
  of the code signals and the declared floor (ADR 0016).
  `subject_d7_info_file` / `info_value_d7` read a Drupal 7 `.info` without
  changing anything for `.info.yml` subjects. Goldens in
  `tests/golden/detect-source/`, and the source-era fixtures `d7_minimal`,
  `d8_legacy`, `d9_module`, `d11_php_only` and `keep_current`.
- **The `lib-defs` gate**: every function of `scripts/lib/*.sh` is defined in
  exactly one lib, `common.sh` lists each domain lib once, and a hook's
  `_DRUPILOT_LIBS` covers every lib it reaches (a static call scan);
  `check.sh --compare-pre-split=REF` also compares the function set with a git
  ref.
- **Unit tests and the `unit` gate.** `tests/lib/assert.sh` is a portable
  assertion library (bash 3.2, BSD/BusyBox, jq 1.6; no bats) with its own
  self-test; `scripts/dev/unit.sh` runs it and every `tests/unit/*.sh` with the
  same bash, and `scripts/dev/check.sh` runs that as its new `unit` gate
  (`--gate` is now an alias of `--only`). A test passes only with its summary
  line, at least one assertion and no failed one. `t_isolate` sets
  `DRUPILOT_NONINTERACTIVE=1`, so no test can block on one of drupilot's
  prompts on any platform; where `setsid --wait` and `timeout` exist a test
  also runs detached from the terminal and under a 300 s timeout, and Ctrl-C
  stops the run and the running test. The first
  tests freeze 0.9 behaviour: `config_get` precedence, `version_ge`, the
  `project_state_path` key (symlinked paths included), `lock_resolve`,
  `choose_one` pre-answers, the `keep-current` core strategy, the hooks'
  fail-safe contract (malformed stdin, no jq, a HOME no process can write, on
  payloads that reach each hook's real work) and
  the invariant tests INV1, INV2, INV4, INV5, INV7, INV8, INV9, INV10 and INV11
  (INV3 and INV6 are stubs owned by later milestones; `tests/INVARIANTS.md` maps
  all twelve), plus `sessionstart_writes_nothing`.
- **Hook latency baseline.** `scripts/dev/hook-latency.sh` measures each hook's
  p50/p95 on a fixed payload; the 0.9 numbers are recorded in
  `tests/baseline/v0.9.0/hook-latency.json`.
- **Contract snapshots and the `contract` gate.** `scripts/dev/contract.sh`
  freezes the 0.9 public surface in `tests/contract/*.json`: the commands (an
  `argument-hint` token may only be added, in order), skills and agents,
  `config/choices.json`, the key sets of `preflight --json`, the port-summary v1
  and `core-strategy --json`, the generated branch/patch/test-bed names, the
  enums (preservation, stages, `d10_support`, ...), each read from the code
  that emits it, and every script's documented exit codes. An intended change
  is an entry in `tests/contract/allowed-changes.json`, pinned by the sha256 of
  the new snapshot (a snapshot changed twice has two entries).
- **Router evals and the `evals` gate.** `scripts/dev/evals.sh` checks the
  router statically: the ordered tab sequence of a guided `full` run, the
  mode words, the mode-inference rules (each cue bound to the mode its rule
  gives it, a bare `/drupilot` included) and the prompt rules that keep an
  `auto` run tab-free and push-free (`tests/evals/router/`). A command's tabs include the ones it shows by
  header, so the refactor stage's reuse of the port's "Drupal 10 check" tab is
  part of the frozen sequence. `--live` replays the inference cases and each
  command's tab order through `claude -p` with every tool call denied by a
  hook (pass at 90% or more; opt-in, never in CI); an `auto` run must answer
  NO_TABS, and a failed or empty run never counts as a pass.
- **Golden outputs and the optional `golden` gate.** `scripts/dev/golden.sh`
  absorbs `baseline-0.9.sh --check` (the smoke test `baseline` is gone; the
  gate runs with `--smoke`/`--ci`, so on every CI leg) and checks
  `tests/fixtures/legacy_widgets.golden/`: the patch and raw Rector, PHPStan
  and PHPCS JSON of the scripted `legacy_widgets` port recorded in the DDEV lab
  (core 11.4.8, PHP 8.3, digests off), byte-identical with v0.9.0's, each file
  pinned by `sha256` in `golden.json`. `tests/fixtures/autologout.pointer.json`
  pins the autologout 8.x-1.4 corpus by commit and tarball hash.

- **The `version` gate.** `scripts/dev/check.sh` checks that plugin.json
  equals the released CHANGELOG heading of highest SemVer precedence (so a
  0.9.x section merged from main above a 1.0 pre-release is fine), that a `v*`
  tag on HEAD is `v<version>`, that `main` never carries a pre-release version
  (also on a pull request into it, through `GITHUB_BASE_REF`), and that
  `config/migrations.json` is coherent (valid variable names, aliased keys
  declared in `config/config-reference.json`). `semver_gt` in `common.sh`
  compares versions with pre-releases (`version_ge` strips them).
- **`scripts/dev/release.sh`** cuts a release: version checks (SemVer
  precedence, pre-releases included), plugin.json, the CHANGELOG heading and
  compare links, `claude plugin validate` and `check.sh --ci`, then a
  `chore(release)` commit and an annotated `vX.Y.Z` tag. It never pushes;
  `--dry-run` writes nothing. An unchanged pre-release can be promoted to its
  release (`1.0.0-rc.N` -> `1.0.0`) with an empty `[Unreleased]`.
- **Alias layer for renamed settings.** `config/migrations.json` (no row
  yet) lets `config_get` resolve an old key name, or one old value, to the
  new key, from the environment and then from `.drupilot.json`, with one
  deprecation warning per process (decided when `common.sh` is sourced, so
  the `$(config_get ...)` subshells do not repeat it); the environment still
  wins over every file tier.
- **`config/config-reference.json` and the `config-keys` gate.** Every
  `DRUPILOT_*` key the scripts, hooks and prompts read is declared with its
  tier, type, enum, default source and docs page; the gate warns on an
  undeclared read or an inconsistent entry, and fails when a
  `config/defaults.json` comment grows past 1800 characters.

- **The docs site (infrastructure).** `mkdocs.yml` and `docker-compose.yml`
  build an English-only site from `docs/` with Zensical 0.0.67 in Docker
  (`docker compose up docs`; `docker compose --profile build run --rm
  docs-build` for the strict build; it also builds with Material for MkDocs
  9). `scripts/dev/gen-docs.sh` generates its reference pages (commands,
  configuration, choices, scripts, skills and agents, toolchain, Drupal
  deprecations) from the sources, byte-identical on every platform;
  `docs/reference/state.md` documents the per-module state record. The new
  `docs` gate fails on drift, on a page missing from the nav or a nav entry
  missing from `docs/`, on a plugin file citing a README section or a missing
  page, and on a broken link between pages (a root `FLOW*.md` is only
  noted). `.github/workflows/docs.yml`
  builds the site on every pull request and deploys it to GitHub Pages only
  on a release tag (`vX.Y.Z`, never a pre-release such as `v1.0.0-alpha.1`)
  or a manual run.
- **Architecture decision records** in `docs/contributing/adr/`: the owner's
  answers to the 1.0 plan's open questions (0000), the lab spikes of M2 (0001
  toolchain cell 11, 0002 the Rector compat pass, 0003 PHPCompatibility, 0004
  the provisional Drupal 12 cell, 0006 hooks keep `ask` under headless
  `claude -p`) and the decisions taken while building M1 and M2 (0007–0014).
- **JSON Schemas for the persisted artifacts** (`schemas/`): the port
  summary (v1), `assess.json`, `last-test.json`, `port-manifest.json`, the
  lockfile and `preflight --json`, describing 0.9 as it is.
  `scripts/dev/schema-check.sh` validates the 0.9 instances (the baseline
  captures, lab samples in `tests/baseline/v0.9.0/samples/` and a live
  preflight) with `check-jsonschema` 0.38.2 where installed (CI, or a pinned
  Docker image) and always with a jq structural validator; the new `schemas`
  gate runs it.
- **Version data, with its sources.** `config/targets/{10,11,12}.json` (one
  file per Drupal major: status, release and end-of-life dates, the oldest
  core a site must run before it can update, every minor's newest tag, PHP
  floor, recommended PHP, PHP support from drupal.org's requirements table,
  Symfony/Twig majors and PHPUnit/Coder/PHPStan constraints, the core modules,
  themes and libraries each major removed, the per-minor drupal-rector sets),
  `config/php/versions.json` (each PHP minor's lifecycle and tool ids) and
  `config/php/rules.json` (the PHP compat, deny, report-only and
  removed-without-rule entries), `config/paths/eras.json` and `graph.json` (the
  source-era fingerprints and the upgrade hop graph). Every value names its
  source and whether it was verified; an unknown value is `null` or a minor
  `{"status": "detect"}`. Schemas in `schemas/` (target, php-versions,
  php-rules, paths, catalog). The removals follow the core tree at both
  tags: every module (nested ones included, such as
  `node_storage_body_field` and `search_node`), theme and
  `core.libraries.yml` key that disappears at a major's .0 is listed (22
  libraries in 10.0, 14 in 11.0, 3 in 12.0), and
  Migrate Drupal and Migrate Drupal UI are recorded as still shipped in
  12.0.0-beta1 with `lifecycle: obsolete`.
- **`scripts/dev/refresh-data.sh`** (developer only, never run by a port)
  regenerates the derived fields of `config/targets/*.json` from packagist and
  git.drupalcode.org at each minor's newest tag, keeps the hand-maintained
  fields, checks every removed extension and library against the core tree at
  both tags, reports any extension (every `.info.yml` under `core/modules`
  and `core/themes`, nested modules included, listed from a tree-only git
  fetch of each tag) or library that disappears at a major's .0 without
  being listed, and reports a drupal.org page (read
  through api-d7) that changed since it was read. Every fetch is cached;
  `--offline` runs are byte-identical, and nothing is written unless every
  fetch succeeded.
- **The `data` gate** (`scripts/dev/data-check.sh`): the version data and any
  `config/catalog/*.json` match their schema, every value names its source,
  every node a hard gate reads is verified and never "announced", and the
  files agree with each other. The `schemas` gate validates the same files
  with `check-jsonschema` too.
- **`scripts/lib/plan.sh`**, sourced by `common.sh`: `target_get`,
  `php_window`, `php_bounds_for_range` (the PHP window of a declared core
  range: `^10 || ^11` gives 8.1 to 8.5; nothing when a major is not in the
  data) and `core_version_cmp`, which orders
  pre-releases (`12.0.0-beta1` < `12.0.0`) but reads a minor or a branch as
  the whole branch (`12.0.0-beta1` == `12.0`).
- **`docs/reference/version-matrix.md`**, generated from the version data by
  `scripts/dev/gen-docs.sh`.
- **Data snapshots for the goldens.** Each golden's `data_hash` is the
  sha256 of the version data it was computed with, vendored under
  `tests/fixtures/data-snapshots/<hash>/`; `golden.sh` checks the goldens
  against that snapshot (`baseline-0.9.sh --data-dir`), never against the
  live `config/` (the baseline golden's scripts read the snapshot through
  `DRUPILOT_VERSION_DATA_DIR`), so a data commit never changes an existing
  golden. An edited or missing snapshot fails, and so does one no golden is
  pinned to; `golden.sh --update` vendors the live data as a new, verified
  snapshot, repins, and (without `--only`) removes the unused ones.

- **The toolchain matrix.** `config/toolchain-reference.json` (schema 2,
  `schemas/toolchain.schema.json`) holds one cell per Drupal major family:
  cell 11 (ADR 0001), the provisional cell 12 (ADR 0004, not pinned until it
  is re-verified in M6), `d7-pre`, the PHPCompatibility set (ADR 0003), and
  `legacy_v1`, the set drupilot 0.9 shipped. A test-bed uses the cell its
  installed core major names; the lock records it (`toolchain_cell`), and
  `install-toolchain.sh --json` reports it (`cell`). A lock drupilot 1.0
  creates starts as `{"schema": 1}`, which is how a lock 0.9 created is told
  apart. ADR 0015.
- **The Rector compat pass** (ADR 0002). `templates/rector-compat.php.tmpl`
  registers only PHP deprecation fixes whose output still runs on the PHP
  floor (today `ExplicitNullableParamTypeRector`: `Foo $x = NULL` becomes
  `?Foo $x = NULL`) and no set. `run-rector.sh` renders it at the Drupal root
  and runs it right after the official pass when the floor is below PHP 8.4
  and the declared core range runs on 8.4 or later. Its `--json` reports it
  (`compat_status`, `compat_files`, `rule_hits.compat`, errors with `pass: 3`)
  with `php_floor` and `php_ceiling`; its dry-run record holds the compat
  pass's `--apply` to what it announced, and a crash counts as an
  official-pass crash (exit 3), although the rule record of what the
  official pass already applied is kept. `render-templates.sh` gains the
  `rector-compat` target (`--only rector` implies it; `skipped` when no
  compat rule applies) and `php_floor`/`php_ceiling` in its `--json`. New
  helpers: `php_constraint_floor` (`plan.sh`: the lowest PHP a `require.php`
  constraint admits), `rector_php_bounds`, `rector_compat_needed`,
  `rector_floor_tokens`, `rector_config_floor` and `rector_config_pristine`
  (`common.sh`).
- The `data` gate checks that every rule `templates/rector.php.tmpl` skips is
  `drupal_safe: false` in `config/php/rules.json`, and that every rule of
  `templates/rector-compat.php.tmpl` is a `drupal_safe` compat rule there.
- **`DRUPILOT_LOCK_LOCATION=state|project`** (T-M4-16, AR-14, OD-06;
  default `state`). With `project`, the Drupal root's lock lives at
  `<root>/drupilot-lock.json`. drupilot's managed ignore block leaves it out,
  so a team can commit it and share the frozen core, toolchain, digests SHA
  and upgrade plan.
  - It applies only to your own Drupal root with an installed core. It does
    not apply to a test-bed drupilot built or will build for a loose module
    (the draft plan is frozen before the bed exists), a root holding placed
    modules, or a module repo carrying its own core. Those keep the state dir,
    and `lock-sync.sh` and `upgrade-path.sh --freeze` warn about it.
  - The lock moves at its next write: it is linked into place atomically, and
    the state copy is retired as `.moved-to-project`, never read again.
    Until the move the state copy is read; `lock_clear` removes both.
  - With `state`, a lock left at the root is reported, not read.
    `make-patch.sh` never puts `drupilot-lock.json` in a patch.
  - Every reader goes through `lock_path` / `drupilot_lock_file`; the
    `hard-rules` gate's new `LOCK` rule fails on a lock path spelled anywhere
    else. `lock_get` and `lock_show` no longer create the state dir.
- **`config/pipeline.json`, the stage catalog** (T-M4-13, AR-07): the
  ordered stages of a port.
  - The ids are `doctor`, `plan-draft`, `setup`, `assess`, `plan-final`,
    `d7-rewrite`, `upgrade`, `php`, `residual`, `validate`, `test`, `report`,
    `refactor` and `contribute`. They are public and stable from 1.0 on.
  - Each stage carries its label, kind, weight, conditions, skip reason, tabs,
    sub-steps, outputs, gate, the `state.json` coarse stage it records, and
    the skill step that defines its procedure.
  - `schemas/pipeline.schema.json` validates it (the `schemas` gate), and
    `docs/reference/pipeline.md` is generated from it.
- **The staged PHP runtime and `anchor.php`** (T-M4-04, AR-23, 05-R5).
  - `stage_runtime ROOT` (`scripts/lib/cache.sh`) copies the plugin's PHP
    helpers (`scripts/php/*.php`) into `<root>/.drupilot/runtime/`, where the
    bed's container can run them. Every copy is verified by its sha256: a
    tampered or missing one is staged again. The set's hash is kept in the
    lock as `.runtime_hash`.
  - The first helper, `scripts/php/anchor.php`, gives each `{file, line}` its
    anchor: the innermost `Namespace\Class::method` or function (closures,
    arrow functions and anonymous classes are transparent), or `{file}`. It
    uses `token_get_all`, so it needs no dependency.
  - It ran on the `tests/fixtures/anchor` files (traits, enums, interfaces,
    braced namespaces, a mixed `.module`) on PHP 8.1, 8.3 (in the bed) and
    8.5.
  - The local patch never includes `.drupilot/runtime/` (INV10 test).
- **`DRUPILOT_LENIENT_DEPS`** (T-M4-17, AR-08, AR-28; default `off`): a
  comma-separated list of `drupal/<project>` packages lets contrib
  dependencies whose `drupal/core` constraint does not admit the test-bed's
  core install there anyway, so the module's tests can run.
  - `install-toolchain.sh` installs `mglaman/composer-drupal-lenient`
    (`.packages.lenient`, `^2.0`) and adds the packages to the bed's
    `extra.drupal-lenient.allowed-list`.
  - Only on a test-bed drupilot built; a warning skips it on your own project.
  - The list in effect (`lenient_packages`) is kept in the lock
    (`.lenient_packages`), in `install-toolchain.sh --json` and in
    `last-test.json` (`lenient`). The port report names it next to the
    preservation verdict, which it never changes (CC-14).
- **Raw tool reports and `findings.json`** (T-M4-05, AR-10, ADR 0022).
  - `scripts/ai/extract.sh --subject DIR [--stage S]` runs a stage's
    deterministic tools and keeps each report as
    `<state>/raw/<NN>-<stage>-<tool>.json`. The tools are Rector (a dry-run),
    PHPStan, PHPCS, port-safety, the signature scan and the metadata lint.
    Each report has root-relative paths, sorted keys and its timestamps under
    `meta`. The anchor of every reported line is computed once in the bed
    (`anchor.php`) and kept as one more raw file.
  - `scripts/ai/normalize-findings.sh` makes `findings.json` from them. Each
    finding has a stable id that never includes the line, a subject-relative
    file, an anchor, a symbol, a normalized message, an occurrence, a
    severity, a `scope` (`current` or `next-major`) and a `class`. Findings of
    different tools about the same symbol at the same anchor are merged into
    one, with `sources[]`. An error PHPStan reports in a trait (once per class
    that uses it) is kept in the trait's file, as many times as the class
    context with the most copies. `tools` records each
    tool's verdict (`ok`, `partial`, `failed`, `missing`), so a crashed tool
    never reads like a clean run, and a failing `classify-deprecations.sh`
    stops the script (exit 3) instead of losing the deprecation classes. The
    script needs only jq and a sha256 tool, so the goldens run on every CI
    leg; thousands of findings take seconds.
  - `schemas/findings.schema.json` is the contract (the `schemas` gate).
    `tests/golden/findings/` holds the lab recordings of `legacy_widgets`
    and the monorepo's `acme_core` and `acme_api`. Two recordings of the same
    tree gave the same bytes outside `meta`.
  - `docs/reference/state.md` documents the raw files and the findings.
- **The recipe catalog `config/recipes.json`** (T-M4-06, AR-11, ADR 0023):
  what drupilot does with each kind of finding.
  - `scripts/dev/gen-recipes.sh` generates it from the catalogs, the one
    source of truth (CC-33): `config/deprecations.json`,
    `config/port-checks.json` and the new `config/metadata-checks.json`.
    The `data` gate runs `--check`, so it is never edited by hand.
  - A catalog entry may carry a `recipe` block that turns it into a
    deterministic codemod or changes its lane. The scripts that read the
    catalogs ignore the block, so their outputs are unchanged.
  - 42 recipes: 30 for the AI, with the catalog's text as their template; 8
    for a person; 4 codemods.
  - The codemods:
    - a required `CacheableMetadata` hook parameter made optional
      (`hook_entity_operation`, `_alter`), only when the body does not use it;
    - a class name in a `.yml` file given the case of its file;
    - a submodule's `core_version_requirement` set to the module's own
      plan's range, never above the declared floor.
  - `scripts/ai/apply-recipe.sh` applies one codemod to one finding with the
    `ere-replace`, `yaml-edit` and `info-yml` engines. It writes only an
    exact change whose postconditions hold; anything else is `no-match`, and
    nothing changes.
  - A postcondition on the function's body reads it whole: a heredoc or a
    `/* */` block never ends it early, and a line starting with `*` outside
    a comment is code.
  - Every codemod has `before/`, `after/` and `expect.json` fixtures in
    `tests/fixtures/recipes/`. `schemas/recipes.schema.json` validates the
    catalog, and `docs/reference/recipes.md` is generated from it.
- **The worklist** (T-M4-07, AR-10, ADR 0024). `scripts/ai/classify.sh`
  turns `findings.json` into `worklist.json`: every finding gets a lane, and
  the findings of one file, anchor and lane make one item.
  - The lanes, in priority order: `rector`, `rector-custom`, `codemod`,
    `ai-templated`, `ai-free`, `test-adapt` (a file under a `tests/`
    directory), `human` and `deferred`.
    `deferred` holds the next-major deprecations, which never reach an AI
    lane, plus info and style findings.
  - The recipe of a finding is the first that matches (rule, symbol,
    message) and whose conditions hold, its required core against the
    declared floor included. A codemod that cannot apply hands its finding to
    `ai-templated` with its text.
  - `scripts/ai/apply-recipes.sh` applies the open codemods (step S6) and,
    with `--reextract`, re-runs the tools on the new tree (S7).
  - Each application is a line of the hidden `actions.jsonl`, with the
    file's hash before and after. The classifier reads it: a codemod that
    changed nothing, failed or did not clear its finding is not tried again,
    and one whose change was reverted is.
  - A project overlay (`<root>/.drupilot/recipes.json`) is checked before
    use: a recipe in an unknown lane, without a 12-hex version or a kind, or
    with a `message_ere`/`file_ere` that does not compile makes `classify.sh`
    exit 1.
  - `schemas/worklist.schema.json` is the contract. Worklist goldens for
    `legacy_widgets`, `acme_core` and `acme_api` are computed Docker-free
    from the findings goldens, and a test keeps next-major findings out of
    the AI lanes.
- **The viability verdict is computed** (T-M4-09, 07-R4, AR-10, ADR 0025).
  `scripts/analysis/assess.sh` runs the assess stage and writes
  `assess.json` and `viability-report.md`; the skill only narrates them.
  - The three rubric counts come from `findings.json`:
    - `manual`: each call of a current hard or unknown deprecation that no
      Drupal Rector rule changes in the same function, plus the signature and
      port-safety errors;
    - `hard_breaks`: the categories of the new
      `config/catalog/hard-breaks.json`, the 0.9 greps with each fact verified
      in core;
    - `blocking_deps`: `deps-status.sh`'s blockers.
  - The digests layer is no longer part of the assessment, so a deprecation
    only a digests rule fixes now counts as manual.
  - When Rector, PHPStan, the port-safety checks or the signature scan gave
    no verdict, the verdict is `provisional`: it goes to
    `assess-provisional.json` (never `assess.json`), the stage is not
    recorded, and the exit code is 3.
  - It needs the test-bed's Drupal root, and reads the settings there.
  - The S/M/L/XL table is the 0.9 one, first match wins, and `rubric.rule`
    keeps the rule that matched. Soft and next-major findings never count.
  - `assess.json` gains `schema: 1`, `tools`, `worklist`, `findings_hash`,
    `worklist_hash`, `subject_digest` and `meta`; the same tree, lock and
    drupal.org answers give the same document outside `meta`. Assess goldens
    for `legacy_widgets`, `acme_core` and `acme_api` are computed Docker-free
    from the findings and worklist goldens.

- **The digests pass remembers your verdicts and skips what drupal-rector
  already does** (T-M4-08, 03-R17, 05-R6).
  - `run-rector.sh --digests` runs a filtered `all.php` (ADR 0026). It
    leaves out the rules the official pass already applies, from
    drupal-rector's `docs/implemented-digests.yml` at the installed version:
    fetched, cached, and its hash frozen in the lock
    (`.digests.implemented_yml_*`). An entry counts only when every class it
    names is registered in a set your `rector.php` loads. drupal-rector
    implements most of them in its Drupal 11 sets, which a port to 11 does
    not load, so those still run in the digests pass, and so do the
    config-only entries (the file names no class for them).
  - It also leaves out the rules you rejected for the module.
  - It fails closed: an `all.php` it cannot read whole stops the digests
    pass (exit 4) rather than drop a rule silently. Once the module has
    verdicts, an `--apply` needs a dry-run of the same sources and digests
    rules with a verdict on every rule it changed files with, and runs no
    rule that dry-run did not (exit 4 otherwise). A refusal prints its own
    remedy, never the crash advice.
  - `scripts/analysis/digests-decisions.sh` records each verdict, keyed by
    the rule, the digests SHA and the module's sources, in the hidden
    `digests-decisions.json`.
  - `run-rector.sh --json` reports `digests_filter` and `digests_review`.
    `/drupilot-port` asks only about the pending rules: a second port of the
    same sources asks nothing. An autonomous run's recorded defaults
    (`digests-decisions.sh --auto`) are replayed only by another autonomous
    run (`run-rector.sh --auto`).
  - `/drupilot-clean` (or `digests-decisions.sh --clear`) forgets the
    verdicts. `lock-sync.sh --refresh` and `DRUPILOT_DETERMINISTIC=false`
    fetch the yml again and freeze its new hash.

- **The port manifest is generated** (T-M4-10, AR-10, 01-R9, ADR 0027).
  `scripts/ai/manifest.sh` builds `port-manifest.json` (schema 1) from what
  the scripts recorded, never from memory:
  - the worklist, by lane and status, and the codemods still in effect;
  - the Rector rules and files of the applying run (`rector-rules.json` now
    lists the files) and of the attribute pass (`convert-attributes.sh
    --apply` now keeps `attributes-rules.json`);
  - the digests verdicts and the decision log;
  - the git diff against the port's base: files changed, and the manual
    edits (the files neither Rector nor a codemod changed).
  - The model's only input is the rationale, keyed by worklist item id: an
    unknown id is refused, and an earlier rationale is kept for the items
    still there.
  - It refuses scans of other sources than the module now (the extraction
    index records the sources' digest), so the assess stage's pre-port
    reports are never taken for the port's. A tool that printed no report is
    left out, never shown as "0 errors".
  - The files left out are make-patch.sh --local's (drupilot's files, the
    patches, the local-environment residue); paths keep their non-ASCII
    names. The applying Rector runs of one port add up in rector-rules.json
    (its new `port_base`), so a digests apply no longer hides the official
    pass's files. The actions log's hash leaves out each record's
    time, so the same actions give the same manifest.
  - `port-report.sh` renders the lane × status table, the codemods and the
    rationale. A manifest golden pins the generator on the lab's
    `legacy_widgets` port.

- **Concept pages for the deterministic core:** `docs/concepts/pipeline.md`
  (the stages, the findings-to-changes loop, the stage contract, the
  fixpoint gate) and `docs/concepts/determinism-and-replay.md` (pinned
  inputs, canonical artifacts, the fixpoint check, run records).
- **The pipeline's stage contract** (T-M4-12, AR-07, ADR 0028).
  `scripts/ai/pipeline.sh` runs `upgrade`, `php` (a placeholder until M5),
  `validate` and `report` in catalog order.
  - Before each stage it records a git checkpoint of the module
    (`refs/drupilot/stages/<run>/<stage>`; the index and HEAD untouched). A
    failed stage puts the tree back at its checkpoint and stops the run.
  - The records are `stages.json`, with input and output digests (plan,
    lock, sources). A stage whose output is the current state is not run
    again, so an interrupted port resumes where it stopped.
  - A plan with no hop skips `upgrade` (`same-major`). A raw report under
    another stage number fails the stage.
  - `/drupilot-port` applies the official Rector pass through the `upgrade`
    stage, and checks the fixpoint, writes the manifest and renders the
    report through the last three stages.
- **The fixpoint gate** (T-M4-11, AR-16, 05-R9, DET-8).
  `scripts/analysis/fixpoint.sh` runs at the end of a port or a refactor. It
  extracts again and checks that Rector, the codemods and the processed
  lanes (`rector`, `rector-custom`, `codemod`) have nothing left. The
  dry-run is the official pass, so the digests rules never count, and a scan
  with no verdict (Rector, PHPStan, port-safety, signatures, metadata) is
  never a convergence.
  - It writes `fixpoint.json` with the exact items left.
  - `DRUPILOT_FIXPOINT`: `warn` (the default through the betas) reports,
    `enforce` exits 3, `off` skips.
  - Every run is recorded in `runs/<run_id>/run-manifest.json` with its
    input and output hashes (the run id and times under `meta`), and
    `DRUPILOT_RUNS_KEEP` (default 10) are kept.
  - New schemas: `fixpoint.schema.json`, `run-manifest.schema.json`.

### Changed
- **`/drupilot-port` and `/drupilot-refactor` run `manifest.sh`** instead of
  writing the manifest. Divergences stay in the decision log, the
  verification records in their state files, and the learned patterns in
  the catalog; the free-text `validation` list is gone.
- **`/drupilot-assess` and the `viability-assessment` skill** no longer run
  the analyzers one by one, grep for hard breaks or apply the rubric: they
  run `assess.sh` and narrate `assess.json` (the skill has no `grep` left).
  `state.json`'s snapshot reads the assessment time from `meta.generated_at`
  too.
- **`scripts/dev/unit.sh` runs the tests in parallel** (`--jobs N`, default
  the CPUs, at most 8): the unit gate went from 12 minutes to under 2 on a
  developer machine, and the macOS CI leg, which runs the whole gate twice,
  no longer nears its timeout. Results print as each test ends; the `--json`
  summary keeps the tests' order.
  - The default follows the CPUs the process may use (`nproc`, a cgroup CPU
    quota). The per-test timeout grows when `--jobs` exceeds them
    (`--timeout`).
  - Each test runs in its own process group. Ctrl-C or a TERM sends TERM to
    the running tests, then KILL after 3 s, and waits for them: the run ends
    with exit 130 and leaves no process and no temp dir behind.
- **The `config-keys` gate fails** on an undeclared or inconsistent
  `DRUPILOT_*` key instead of warning (T-M3-14). `DRUPILOT_EXPERIMENTAL_D7`,
  which the D7-AUTO message names, is declared (environment only until the
  d7-assisted track lands).
- **rector.php is rendered from the upgrade plan** (T-M3-09, ADR 0019;
  template 5):
  - the plan's per-minor Drupal sets, `defined()`-filtered, with
    drupal-rector's bootstrap file (what its `DRUPAL_10` aggregate registers:
    the same Rector diffs, checked in the lab). When none of them resolves
    (drupal-rector missing), the config stops and `run-rector.sh` reports a
    crash (exit 3), as template 4 did, rather than a pass with nothing to
    change;
  - a backwards-compatibility block only when the plan enables it (`^10.3`
    and later floors: no needless `DeprecationHelper` wrapper);
  - the plan's PHP floor, and the skip list from `config/php/rules.json`.

  `render-templates.sh` and `run-rector.sh` take the subject's frozen plan,
  else a fresh draft (`plan_for_subject`); `render-templates.sh --json`
  reports which (`plan`). The sha256 of every render is kept in the root's
  lock (`.templates`), so an untouched render is regenerated when the plan
  moves and a hand-edited one never is (INV5). A render whose sha256 the lock
  lost counts as hand-edited until it is found equal to the current render
  again (its sha256 is then kept again). The Drupal 8/9 sets stay out until
  their hops are proven (T-M9-03).
- The `sigpipe` gate also flags `| cmp`, which stops reading at the first
  difference.
- **phpstan.neon is rendered from the upgrade plan** (T-M3-09, ADR 0020;
  template 3):
  - `phpVersion: {min, max}`: the plan's floor and PHP target, so PHPStan
    checks the code against every PHP it must run on;
  - `tmpDir: .phpstan-cache/<plan hash>`: one result cache per plan;
  - a profile. `compat` (the plan's, Phase 1) turns off phpstan-drupal's four
    opinion rules (dependency injection, entity storage injection, test class
    suffix, `@internal` parents): a minimal port makes no change they ask
    for, so Phase 1 PHPStan output loses those findings and nothing else
    (checked in the lab). `refactor` keeps every rule as phpstan-drupal ships
    it; `render-templates.sh --profile refactor` renders it, and
    `/drupilot-refactor` does so before its PHPStan run.

  `render-templates.sh --json` gains `phpstan_profile`. An untouched
  `phpstan.neon` follows the plan: `run-phpstan.sh` re-renders it, after a
  backup and with its profile, when the plan moved since (the port's final
  freeze; a refactor refreezes the final plan for the range it applies). A
  template-2 `phpstan.neon`, edited or not, is upgraded after a backup with its
  diff printed; a hand-edited template-3 one is kept.
- **Refactor: the core-target decision is a function of its own.**
  `strategy_decide` computes the decision for any target major (the ranges
  from `config/targets/<T>.json`, the older-major signals as the majors below
  T, the PHP floor never below the kept previous minor's `php_min`), and
  `recommend_core_target` renders `core-strategy.sh`'s JSON from it. For T=11
  every output is byte-identical: a 168-case matrix of subjects and scenarios
  (`tests/unit/core_strategy_matrix.sh`) pins the raw stdout captured before
  the change. For another target major the
  decision uses that target's PHP default (8.5 for 12), and `auto` keeps the
  previous major only while `config/targets/<T-1>.json` does not say `eol`
  (a data commit flips it, X15); the current data changes no output.
- `config/php/rules.json`: the four Rector rules `templates/rector.php.tmpl`
  skips for Drupal reasons (first-class callables, `#[\Override]` on
  methods, readonly properties and classes) are `deny` rows, and
  `p81-null-to-internal` moves from `compat` with `drupal_safe: false` to
  `deny`, so the data lists the whole skip list in the template's order.
- **Refactor: `scripts/lib/common.sh` is split into domain libs** (T-M3-10):
  `core`, `paths`, `config`, `lock`, `cache`, `subject`, `ddev`, `state`,
  `strategy`, `toolchain`, `git`, `interact` and `phpcs`, sourced in a fixed
  order with `plan` by `common.sh`, which every script still sources. The
  move is mechanical: no function is renamed, added, dropped or edited (the
  same 187 function definitions and 18 variables after sourcing, byte for
  byte), and `shellcheck` checks each lib on its own. The hooks source only
  the libs they use (`_DRUPILOT_LIBS`, checked by the `lib-defs` gate), so
  each hook starts faster than in 0.9 (p95 on a developer machine:
  `guard-contrib` 98 ms instead of 108, `post-edit-lint` 156 instead of 163,
  `session-detect-env` 956 instead of 960; T-M3-11).
- **Rector targets the PHP floor of the declared core range, not the PHP
  target** (T-M2-13, ADR 0002). `rector.php` (template marker 4) sets
  `->withPhpVersion(PhpVersion::PHP_<L>)` and `->withPhpSets(php<L>: true)`,
  where L is the lowest PHP the core range `core-strategy.sh` recommends and
  the `require.php` composer will enforce admit, never above
  `DRUPILOT_PHP_TARGET`: usually 8.1 for `^10 || ^11`, 8.3 for `^11`. A
  range leg the version data does not hold (a Drupal 9 leg kept as-is)
  leaves the floor to the enforced `require.php`, else the lowest PHP the
  data knows, with a warning; the compat pass's ceiling comes from the legs
  it does know. 0.9 applied the target's sets, so a port
  that kept Drupal 10 on a PHP 8.3 bed could gain PHP 8.3 syntax (a typed
  class constant, `AddTypeToConstRector`) that its PHP 8.1 sites cannot
  parse. For `^11` with a PHP 8.4 target the sets drop from php84 to php83,
  and the compat pass keeps the implicit-nullable fix. A `rector.php` from an
  older template is backed up and regenerated as before; an untouched
  current render of `rector.php` is also regenerated when its floor moves
  (the core target chosen at port time is not the one setup assumed), and
  one of `rector.php` or `rector-compat.php` (whose only input is the
  subject) when it was rendered for another subject of a shared test-bed
  (0.9 reported that as `differs`, exit 3); a hand-edited one is kept with a
  warning. A project's own `rector.php` without
  `withPhpVersion()` gets a warning.
- **Rector skips three more rules** (T-M2-14): `SleepToSerializeRector` and
  `WakeupToUnserializeRector` (`DependencySerializationTrait` defines
  `__sleep()`/`__wakeup()`) and
  `AddOverrideAttributeToOverriddenPropertiesRector` (`#[\Override]` on a
  property needs PHP 8.5), in both Rector configs, still filtered with
  `class_exists()`.
- `config/php/rules.json`: `p81-null-to-internal`
  (`NullToStrictStringFuncCallArgRector`) is `drupal_safe: false`, as the
  template has always skipped it.
- **The `legacy_widgets` H10 golden is re-recorded** (lab, Drupal 11.4.8, PHP
  8.3, cell 11 toolchain). The port patch, `phpstan.json` and `phpcs.json`
  are byte-identical to the M1 recording, and so is every file with the cell
  11 pins alone; `raw/rector-dryrun.json` gains `compat_files`,
  `compat_status`, `php_floor` and `php_ceiling`. The golden is pinned to a
  new data snapshot (the `rules.json` change above).
- **New test-beds get the cell 11 toolchain:** palantirnet/drupal-rector
  1.1.3, rector/rector 2.6.1 and phpstan/phpstan 2.2.16 (were 0.21.2, 2.5.2
  and 2.2.2); the other pins are unchanged. On `legacy_widgets` and
  autologout 8.x-1.4, on PHP 8.3 and 8.5, every port patch is byte-identical
  to 0.9's (spike AR-38). A project whose lock drupilot 0.9 wrote keeps 0.9's
  set, with a notice, until `install-toolchain.sh --source reference`
  refreshes it. A Drupal 12 test-bed resolves its toolchain from the ranges,
  with a warning, while cell 12 is provisional. `known_broken` now names
  rector 2.5.2 with any phpstan from 2.2.6 on, and drupal-rector 1.1.2 with
  rector 2.6.2 or later. The `drupal_rector` range of `config/defaults.json`
  is now `^1.1.3`, so a fallback to the ranges lands on the same set. With
  1.1.3, `convert-attributes.sh` gives byte-identical results on the
  fixtures, and it now converts a plugin annotation with a keyless value
  (`@FormElement("x")`), which 0.21.2 emitted without its argument and the
  script restored. Because 1.1.x matches an existing attribute by its short
  name, `convert-attributes.sh` now reads every name of an attribute group
  (`#[Cacheable, Block]`, also over several lines) when it decides which
  files to skip, and restores a file whose annotation was removed with no
  attribute added.
- `php_supported_for` reads `config/targets` and `config/php/versions.json`
  instead of a table in `common.sh`. Its answers are unchanged (a unit test
  pins the whole grid). `DRUPILOT_VERSION_DATA_DIR` (internal) points it at
  another copy of the data.
- The jq schema validator moved to `scripts/dev/jsonschema.jq` and learned
  `anyOf`, `pattern`, `propertyNames`, `minItems`, `minLength` and a schema
  as `additionalProperties`. Every `$ref` of every schema must resolve
  (checked once per schema, whatever the instances reach), and a pattern's
  final `$` no longer matches before a trailing newline (as in JSON
  Schema).
- The logo moved from `assets/` to `docs/assets/` (the README image paths
  follow), and `/drupilot-status` and `scripts/env/state.sh` cite
  `docs/reference/state.md` instead of a README section.
- CI installs `check-jsonschema` 0.38.2 on the Ubuntu and macOS legs.
- The `smoke in <image>` CI jobs may run 30 minutes (was 15): debian:12-slim
  runs the unit tests with mawk and jq 1.6, and the resolver's tests made it
  pass 15 minutes.
- The `checks` CI job may run 35 minutes (was 20): on macOS it runs the
  whole gate twice, and the second run hit the limit.
- **`subject_digest` uses algorithm 2** (AR-13, T-M4-02): it also hashes
  `*.twig`, `*.js` and `*.css`, after a header line, so **every existing
  digest changes once**. A test run, negative control, core matrix or
  metadata lint recorded by drupilot 0.9 no longer counts as fresh, until it
  is re-run:
  - `/drupilot-status`, the port report and the layer report show it stale
    (`stale_reason: "digest-algorithm"`);
  - the next step after a green 0.9 run is `/drupilot-test` again;
  - a failing 0.9 verdict (a regression, a failed core matrix) keeps blocking
    `port-summary --strict`, since its sources may be unchanged. A result on
    sources that changed since (`"sources-changed"`) still never blocks.

  `digest_freshness` gives the verdict for one record.
  Every record that keeps a `subject_digest` now keeps `digest_algo: 2` next
  to it (`last-test.json`, `test-baseline.json`, `negative-controls.json`,
  `core-matrix.json`, the Rector dry-run record and
  `lint-extension-metadata.sh --json`, whose v0.9.0 baseline captures list
  the change).
- **No timestamp outside `meta`** in the records drupilot compares or hashes
  (AR-13, DET-2): `rector-rules.json` keeps `generated_at` and the host path
  of the subject under `meta`; the `negative_controls` summary of
  `last-test.json` no longer carries each control's `at`, which moves to
  `meta.negative_controls` (and stays in `negative-controls.json`). The
  `last-test.json` schema accepts both shapes.
- **Deterministic tool invocation** (T-M4-03, 05-R2, DET-1, DET-2).
  - `run-rector.sh` runs every pass with Rector's JSON report
    (`--output-format=json --no-progress-bar`). The changed files and the rule
    hits come from its `file_diffs` and `applied_rectors` instead of parsing
    the console. A person still sees each diff and its rules on STDERR.
  - Its `--json` gains `file_diffs` (`[{pass, file, applied_rectors, diff}]`,
    sorted by file: Rector's parallel jobs end in any order) and `runner`.
    Rector's file errors are sorted too.
  - `run-phpstan.sh` and `run-phpcs.sh` sort their reports (files by path,
    messages by line) and add `drupilot.runner`. `runner` is `{runner:
    ddev|host, php_version, tool_version}`. Every 0.9 key is kept.
  - In deterministic mode, these cases exit 3 (`DRUPILOT_DETERMINISTIC=false`
    accepts them). This also applies to the attributes pass:
    - a tool whose installed version differs from the one the lock pins (the
      message names both remedies: restore the pins with `install-toolchain.sh`,
      or accept the installed versions with `lock-sync.sh`);
    - a host run on a root that has a DDEV project while the ddev CLI is
      there. Without ddev, the analyze profile runs on the host by plan.
  - A DET-1 refusal still prints the documented `--json` shape of exit 3 (Rector
    `errors[].pass` 0, PHPStan `crashed`, PHPCS `drupilot.error`, the attributes
    pass `status: "error"`). The prompts read it as "the tool did not run", not
    as a crash to repair with `--source reference`.
  - Under DDEV the digests checkout is copied under
    `<root>/.drupilot/digests/<sha>/`, so that pass runs in the bed instead of
    on the host's PHP. A config under the root is passed relative to it. An
    explicit `--config` outside the root is staged alone. A failed copy is a
    digests error (partial, exit 4).
  - Two lab runs give byte-identical canonical reports.
- **The `legacy_widgets` raw goldens are re-recorded** (T-M4-03, lab L-M4) with
  the deterministic tools. The H10 patch is unchanged.
  - `rector-dryrun.json` gains `file_diffs` and `runner`.
  - `phpstan.json` and `phpcs.json` gain `drupilot.runner`.
  - PHPStan's messages on one line come in identifier order.

### Deprecated
- **The 0.9 strategy vocabulary** (T-M3-07, CC-07), kept for all of 1.x and
  removed in 2.0.0. The `DRUPILOT_KEEP_D10` boolean and an old value in a
  `DRUPILOT_CHOICE_CORE_TARGET` pre-answer warn once per run. The setting's own
  old values are accepted silently, since drupilot still writes them for
  Drupal 11.
  - `DRUPILOT_KEEP_D10` (any 0.9 spelling of the boolean): use
    `DRUPILOT_CORE_TARGET_STRATEGY` (`keep-previous` / `target-only`). It is
    still honored only while the strategy is `auto`.
  - The strategy values `keep-d10` and `d11-only`: use `keep-previous` and
    `target-only`. For Drupal 11 drupilot still writes and prints the 0.9
    names (`core-strategy.sh --json`, the lock, `state.json`, a persisted
    core-target answer), so a 0.9 reader sees no change.
  - The `CORE_TARGET` tab's options are `auto`, `keep-previous`,
    `target-only` and `widest`. A 0.9 pre-answer
    (`DRUPILOT_CHOICE_CORE_TARGET=keep-d10`) is accepted without re-asking
    (`choice.sh`, `choose_one`); for Drupal 11 `choice.sh` still reports and
    persists it under its 0.9 name. The "Drupal 10 check" tab keeps its own
    `d11-only` option.
  - `make-issue.sh --d10-unverified`: use `--prev-major-unverified`.
  - The `d10_support` field is to get its `prev_major_support` twin in
    port-summary v2 (a later 1.x release).
  - `preflight.sh`'s strategy check accepts both vocabularies.

### Fixed
- **A PHPStan run whose parallel worker died is a crash, not a clean run.**
  When a worker reaches its memory limit, fails or times out, PHPStan drops
  that worker's file errors and still exits 1. `run-phpstan.sh` (and
  `verify-core-matrix.sh`) recorded such a run as `findings`, so
  `findings.json` showed PHPStan `ok` with its findings missing, and the
  result depended on the machine's memory. A report naming "Child process
  error", "Child process timed out", "PHPStan process crashed" or "Result is
  incomplete" (`phpstan_crash_ere`, verified in PHPStan 2.x's source) is now
  `crashed`, exit 3.
- **Intermittent wrong results and exit 141 under load** (the baseline-0.9
  flakes of PRs #11, #20 and #22): a pipeline ending in `head`, `grep -q` or
  an awk `exit` stops reading early, and under `pipefail` a producer still
  writing then dies of SIGPIPE, which fails the whole pipeline. That made
  `core-strategy.sh` call a `^10.3` -> `^10.3 || ^11` port a MAJOR bump on
  a busy Linux runner, and `lint-extension-metadata.sh` exit 141 with
  BusyBox `ls`. Every such pipeline (about 160) now reads its whole input.
- `install-toolchain.sh --json` failed with jq 1.6 (Debian 12, Ubuntu
  22.04: "syntax error, unexpected and"), so the command printed no JSON
  there; its `ok` value is now parenthesized. The `jq-compat` gate rejects
  that construct (an object value joined with `and`/`or` outside
  parentheses).
- `run-rector.sh` no longer counts a rule Rector only names in a "[WARNING]
  This skipped rule is never registered" notice as applied: `rules` and
  `rule_hits` (and the port manifest built from them) list the rules of the
  "Applied rules:" blocks only (`rector_applied_rules` in `common.sh`).
  Rector 2.6.1 prints that notice for `NullToStrictStringFuncCallArgRector`,
  which drupilot's template skips and its php81 set no longer lists.
- `tests/fixtures/legacy_widgets.EXPECTED.md` no longer calls the fixture valid
  Drupal 10.3 code without qualification: `WidgetImportForm` redeclares
  `FormBase`'s `$loggerFactory` as `private readonly` and typed, a fatal error
  when the class loads. The fixture is unchanged (part of H12).
- **`classify-deprecations.sh` no longer fails on a large PHPStan report.**
  It passed every message to jq as one argument. Linux caps an argument at
  128 KiB, so a module with a few hundred PHPStan errors stopped the script
  with "Argument list too long". The records now go through a file; the
  output is unchanged.
- **`run-rector.sh` now re-renders `rector-compat.php` for the module it
  runs on** (found by the T-M4-05 lab). On a test-bed shared by several
  modules, the compat pass kept the config rendered for the previous module,
  and Rector stopped the pass once that module's path was gone.
  - An untouched render for another module is now backed up and rendered
    again, as `rector.php` already was. An untouched render is one whose
    sha256 the lock keeps, or one that is byte for byte the template's.
  - A hand-edited copy is kept. A warning names any relative `withPaths()`
    path in it that does not exist.
  - Two config backups within the same second no longer share one name, in
    `run-rector.sh` and `render-templates.sh` alike (`config_backup` in
    `scripts/lib/paths.sh`).

## [0.9.2] - 2026-10-04

### Fixed
- `run-phpcs.sh` no longer exits 1 when PHPCS cannot load a project ruleset
  and its message names no ERROR line: an explicit ruleset is refused (exit
  2) and an auto-detected one falls back to Drupal,DrupalPractice, as
  documented.
- `run-phpunit.sh --coverage` checks for a coverage driver (PCOV, or Xdebug in
  coverage mode) first; without one the tests run without coverage flags,
  instead of a PHPUnit warning that a failOnWarning configuration turned into
  a false `regression` verdict.
- `ddev-up.sh` no longer leaves its saved docroot copy in the temp dir when it
  stops early; if the cached core already replaced the docroot, the copy is
  kept and its path reported.
- `/drupilot-status` loads in `claude -p` and without an approval prompt: its
  core-matrix line now calls `core_matrix_summary` instead of an inline jq
  program, which Claude Code refused as an unverifiable `bash -c` script.
- A port manifest whose patch path is relative to the Drupal root no longer
  makes the patch look missing in `port-summary.sh` and `/drupilot-status`.

## [0.9.1] - 2026-10-03

### Added
- **`DRUPILOT_HOME`** — drupilot's hidden data directory (state, lockfiles,
  caches); empty means `$XDG_DATA_HOME/drupilot` (`~/.local/share/drupilot`).
  Read from the environment only. It is the only new key of the 0.9.x line: it
  comes with the data-directory fix below. A leading `~` is expanded; any other
  relative value, like a relative `XDG_DATA_HOME`, is ignored, so hooks and
  scripts never resolve it against different working directories.
- **The frozen v0.9.0 baseline (`scripts/dev/baseline-0.9.sh`).** `--capture`
  ran the Docker-free scripts of the `v0.9.0` tag (a throwaway `git worktree`)
  on copies of the `legacy_widgets` and `monorepo` fixtures and committed their
  normalized output to `tests/baseline/v0.9.0/`: `lint-extension-metadata`,
  `check-port-safety`, `scan-signature-changes`, `detect-php-floor` and
  `core-strategy` per module, `layers`, `port-summary` on a canned state,
  `classify-`/`explain-deprecations` on a committed PHPStan sample (text and
  JSON), the files `render-templates` writes for PHP 8.3/8.4/8.5, the key sets
  of `preflight --json` and `detect-php --json`, the command frontmatter, the
  choices registry and the public `DRUPILOT_*` names. `--check` (the new smoke
  test `baseline`, so every CI leg) compares the checkout byte for byte; an
  intended difference is listed, pinned by its sha256, in
  `tests/baseline/v0.9.0/allowed-diffs.txt`, and `SHA256SUMS` pins the committed
  baseline files. A small input module with PHP 8.2/8.3/8.4 constructs covers
  the PHP floor scan, which no fixture exercised.

### Changed
- **`.claude-plugin/plugin.json` is the single version source.** The marketplace
  entry and `metadata` no longer repeat the version (Claude Code takes the
  manifest's, which wins anyway, and its docs advise against setting both); a
  release bumps `plugin.json` only.

### Fixed
- **Hooks and scripts kept their state in two different places.** The data
  directory came from `CLAUDE_PLUGIN_DATA` when set and from XDG otherwise, but
  Claude Code exports that variable to hooks and not to the Bash tool: the
  post-edit-lint hook never found the PHPCS ruleset `run-phpcs.sh` recorded, and
  linted with `Drupal,DrupalPractice` instead of the project's ruleset. The
  data directory is now `DRUPILOT_HOME`, else `$XDG_DATA_HOME/drupilot`, for
  both (the digests cache moves with it), and `CLAUDE_PLUGIN_DATA` is never
  read. The commands that write state copy, once, any state 0.9.0 left in
  Claude Code's per-plugin data directory (`copy_legacy_state_once`, right after
  their own preflight gate passes: copy-only, never overwriting, each file
  renamed into place only once fully copied, logged, with a
  `legacy-state-copied` marker written only once every file is copied; a retry
  imports only what is still pending); `/drupilot-status`, `/drupilot-doctor`,
  `/drupilot-patch`, the hooks and `preflight.sh` never copy. The state key of a
  path is unchanged, and the cached base core moves with the data dir too.
  `smoke.sh` no longer exports `CLAUDE_PLUGIN_DATA` (that is what hid the bug)
  and gained the `data-dir` and `legacy-state` tests.
- **The GitLab PAT was on curl's command line.** `open-mr.sh` passed it as
  `-H "PRIVATE-TOKEN: ..."`, visible to any local user through `ps` or `/proc`
  while the request ran. curl now reads that header as a config on STDIN
  (`-K -`, written by the shell's builtin `printf`), or from a mode-0600 temp
  file removed right after when curl cannot read STDIN. A token with a line
  break (a CRLF file, a pasted value) is cut at it, with a warning, so it can
  never add a second config line. A smoke test with a stub curl checks that the
  PAT is on no argv and in no output.
- **PHP 8.5 was described as "not confirmed on any Drupal 11 branch".** Drupal
  supports PHP 8.5 from 11.3 on, not on 11.2 or earlier (drupal.org PHP
  requirements, read through its api-d7 JSON). The new helper
  `php_supported_for <core-minor> <php>` answers `yes`, `no` or `unknown` per
  minor. With an 8.5 target, `/drupilot-setup` (`ddev-up.sh`) now warns, when it
  creates the project, if the lock-pinned core, or else the lowest minor the
  Drupal target admits, is older than 11.3 (a dev branch or stability flag is
  not guessed), and again when the installed core is older. The caveat text of
  the setup tab, the session hook, `detect-php`, `run-rector`, the skills, the
  agents and the READMEs now says "PHP 8.5 needs Drupal 11.3 or later".
  Unchanged: `php_target_unconfirmed` stays true for 8.5 (it now means no Rector
  `php85` set is assumed, so Rector still applies `php84`), `detect-php --json`
  keeps its `unconfirmed` key and values, and the PHP_TARGET tab keeps its
  header, options and default; the rendered `rector.php` is byte-identical.
- **The Twig `spaceless` advice pointed at a deprecated filter.** The
  explainer (`config/deprecations.json`), the `minimal-port` skill and
  `/drupilot-port` suggested `{% apply spaceless %}` / the `spaceless` filter,
  which Twig deprecated in 3.12. They now recommend whitespace control
  (`{%- -%}`, `{{- -}}`) and say not to move to the filter.
- **`detect-php-floor.sh` failed on BusyBox (Alpine).** It selected the PHP
  files with `grep --include`, which BusyBox grep does not have: the script
  exited 2 with no output, so `core-strategy.sh` lost the detected PHP floor
  (`require_php` fell back to the target). The files are now selected with
  `find ... -exec grep ... {} +`, and the first signal is the first hit in path
  and line order instead of the directory walk order. `convert-attributes.sh`
  found no custom plugin manager there for the same reason. The `portability`
  gate of `scripts/dev/check.sh` now rejects any `--include`, `--exclude` or
  `--exclude-dir` option on a line where tar, rsync, curl, phpcs or phpcbf is
  not the command (another tool's option, or a grep pattern after `--`, carries
  `# portability-ok`).

## [0.9.0] - 2026-10-03

### Added
- **`scripts/dev/check.sh` — one local developer gate for the plugin.** Runs
  `claude plugin validate .`, `bash -n` and an executable-bit check on every
  script, `shellcheck -S warning`, a lint that rejects `<placeholder>` literals
  inside `` !`...` `` exec spans of commands/skills/agents (they run at command
  load, before the model can substitute them), renders every template with dummy
  values and runs `xmllint --noout` on the XML outputs, and `jq empty` on every
  JSON manifest/config. `--json` summary, `--only`/`--skip`, `--allow-fail` /
  `--allow-known` for failures already tracked, `--ci` to make missing optional
  tools fatal. Read-only and bash 3.2-compatible.
- **Docker-free smoke tests and CI.** `scripts/dev/smoke.sh` runs the scripts
  that need no Docker, DDEV or PHP against fixtures now shipped in
  `tests/fixtures/` (`legacy_widgets` and a small `monorepo` module set, no
  vendor, with their `*.EXPECTED.md`) and asserts the recorded results: every
  script's `--help`, `preflight --profile analyze --json` (exit consistent with
  `ready.analyze`), `detect-php` (default and overridden target), `next-step`
  (setup/doctor), the hooks' fail-safe contract, `check-port-safety` (the
  pre-existing findings, then a removed `implements
  ContainerFactoryPluginInterface` turns `plugin-di` red and, in diff mode,
  "introduced"), `scan-signature-changes` for two floors,
  `lint-extension-metadata` per module, `layers`, and two `--dry-run`s that
  must write nothing. It works on temp copies with its own `HOME`/plugin data
  and every `DRUPILOT_*` unset, runs each script with the same `$BASH` (so it
  proves stock bash 3.2), and has `--only`/`--skip`/`--list`/`--json`/`--keep`.
  `check.sh` runs it as the optional `smoke` gate (`--smoke`, implied by
  `--ci`). The new `.github/workflows/ci.yml` runs `check.sh --ci` on Ubuntu
  and macOS (again under macOS's stock `/bin/bash` 3.2), `check.sh --smoke` in
  the Alpine `bash:3.2` image (BusyBox tools) and in `debian:12-slim` (mawk,
  jq 1.6 — this leg found the jq 1.6 breakage fixed below), and `claude plugin validate .`
  in its own job after `npm install -g @anthropic-ai/claude-code` (no login
  needed). Why: the portability and analyzer guarantees were only checked by
  hand on one Linux box; a regression on macOS/BSD tools or in a scanner's
  verdict now fails a build instead of a user's port.
- **`.shellcheckrc`** so `shellcheck` resolves `common.sh` from both group
  scripts and hook scripts; no check is disabled globally.
- **Portability helpers in `common.sh`:** `lc` (lowercase, replaces bash 4's
  `${x,,}`), `sed_inplace FILE EXPR...` (temp file + `cat >`, keeps inode and
  mode, leaves the file untouched on failure — replaces `sed -i`, whose argument
  differs between GNU and BSD sed), and `ddev_addons_installed` /
  `ddev_addon_version` (read `ddev add-on list --installed -j`, falling back to
  `.ddev/addon-metadata/*/manifest.yaml`).
- **`portability` gate in `scripts/dev/check.sh`.** Rejects bash 4-only and
  GNU-only constructs in the scripts (`${x,,}`, `declare -A`, `mapfile`,
  `sed -i`, `readlink -f`, `realpath`, `grep -P`, `date -d`, `xargs -r`,
  `stat -c`, `find -printf`, `envsubst`); a line can opt out with a trailing
  `# portability-ok` and a reason.
- **`bash` check in `preflight.sh`** (soft, shown by `/drupilot-doctor`): reports
  the bash version from `BASH_VERSINFO` against the supported minimum 3.2.
- **`scripts/env/render-templates.sh` — deterministic config rendering.** Renders
  `rector.php`, `phpstan.neon`, `phpcs.xml.dist` and `.ddev/config.testing.yaml`
  at the Drupal root from the templates (`--root`/`--subject`/`--subject-path`,
  `--only`, `--set KEY=VALUE`, `--dry-run`, `--json`). Each output is validated
  before it is written (no token left; `xmllint --noout`, or `phpcs --standard=<file>
  -e`, for the ruleset; `php -l` for `rector.php`, inside DDEV when it is up). It is
  idempotent and never clobbers a hand-edited config: a file that differs is left
  alone with its diff on stderr (exit 3) unless `--force`, which backs it up to
  `.drupilot/backups/` first. `{{WEBDRIVER_HOST}}` is read from the Selenium
  add-on's compose file. `/drupilot-setup` Step 4 and the `ddev-environment` skill
  call it instead of substituting tokens model-side.
- **`render_template TPL DEST KEY=VALUE...` in `common.sh`.** Literal token
  substitution (awk, values passed through the environment), so a path containing
  `|`, `&` or a backslash can no longer break the render. `run-rector.sh` uses it
  too (byte-identical output for ordinary paths).
- **`run-phpstan.sh --json` adds a `drupilot` key** — `{status:
  clean|findings|crashed, exit_code, phpstan_exit_code, notices, crash}` — next to
  PHPStan's native report.
- **`special-vars` gate in `scripts/dev/check.sh`.** Rejects any script that
  assigns, declares, `read`s into or loops over a bash special variable (`GROUPS`,
  `RANDOM`, `SECONDS`, `LINENO`, `UID`, `EUID`, `PPID`, `BASHPID`, `HOSTNAME`,
  `PWD`, `PIPESTATUS`, `BASH_SOURCE`, ...), whose assignment bash silently ignores
  or overrides; a line can opt out with a trailing `# special-var-ok` and a reason.
  An audit of every script found no other collision than the one fixed below.
- **Core/test-toolchain helpers in `common.sh`:** `drupal_core_version` (installed
  `drupal/core`, from `composer.lock` or `core/lib/Drupal.php`),
  `core_dev_requirement` (the `drupal/core-dev` requirement matched to it, e.g.
  `drupal/core-dev:~11.4.8`; exact for pre-release/dev cores) and
  `phpunit_available` (checks `vendor/bin/phpunit` through `drupal_runner`).
  `config/defaults.json` lists `.packages.core_dev`, so `lock-sync.sh` now freezes
  its exact version too.
- **`last-test.json` records why and what:** `blocked_reason` (why tests that
  exist could not run), `subject_has_tests` and `groups_with_tests`.
- **`scripts/env/install-toolchain.sh` — deterministic dev-toolchain installer.**
  Replaces the hand-written `ddev composer require --dev ...` of `/drupilot-setup`
  (step 3c) and the `ddev-environment` skill. Installs drupal-rector,
  `rector/rector`, PHPStan + extensions, coder, `drupal/core-dev` (matched to the
  installed core) and optionally upgrade_status in one `ddev composer require
  --dev -W`, pinned to the project lock when it holds the whole known-good set,
  otherwise to the shipped reference set (`--source auto|reference|range`,
  `DRUPILOT_TOOLCHAIN_SOURCE`); retries once with the ranges when the pinned set
  does not resolve. Then runs a smoke test and re-syncs the lock. Idempotent (no
  Composer run when everything is already at its pinned version); `--dry-run`,
  `--smoke-only`, `--json`; exit 3 when the installed toolchain is broken.
- **Known-good toolchain matrix, `config/toolchain-reference.json`** — the
  distributed reference lock: drupal-rector 0.21.2, rector 2.5.2, PHPStan 2.2.2,
  extension-installer 1.4.3, phpstan-drupal 2.2.2, deprecation-rules 2.0.5,
  coder 8.3.31, Drush 13.8.0, upgrade_status 4.3.10, verified together in a fresh
  DDEV Drupal 11.4.8 / PHP 8.3 test-bed (install, smoke test, Rector dry-run on
  autologout 8.x-1.4, PHPStan, PHPCS). A fresh sandbox created after a broken
  upstream release still gets a working set. It also documents the two known
  broken combinations.
- **Toolchain helpers in `common.sh`:** `rector_smoke` (a Rector dry-run of a
  trivial file with the Drupal 10 set + `phpstan --version`, through DDEV),
  `rector_output_ok` / `rector_error_excerpt` (shared Rector crash detection),
  `toolchain_diagnostics` (installed vs known-good versions + the fix),
  `toolchain_reference_version`, `installed_package_version`.
- **`DRUPILOT_TOOLCHAIN_SOURCE`** (`auto` / `reference` / `range`), validated
  non-fatally by `preflight.sh`.
- **`scripts/analysis/check-port-safety.sh` — deterministic post-port safety
  checks** (read-only, no toolchain, bash 3.2 + POSIX awk). Flags a class with
  `create()` that does not implement `ContainerFactoryPluginInterface` (4-arg) /
  `ContainerInjectionInterface` (1-arg) itself or through its real ancestry, read
  from the Drupal root's core/contrib (a small verified fallback list covers a
  missing root); a `use` the port removed while still referenced; `new self(` in
  `create()` of a non-final class; first-class callables/closures under Form/Render
  API callback keys; `private`/`readonly` properties in classes using
  `DependencySerializationTrait`; `#[\Override]` while the core range still spans
  Drupal 10; and services/routing/PSR-4 class names whose case differs from the
  file. Every finding is attributed to the port or marked pre-existing by diffing
  against the same base as `make-patch.sh --local` (`--base REF` overrides), and
  its severity comes from the per-check matrix in the new `config/port-checks.json`.
  Tagged lines or `--json`; exit 3 on error findings. Wired as a gate into
  `/drupilot-port` (Step 7), `/drupilot-refactor` (Step 5), the `minimal-port` /
  `full-refactor` skills and the orchestrator's definition of done.
- **`scripts/lib/php-scan.sh`** — shared PHP class heuristics (namespace, imports,
  class headers, traits, methods with parameter counts, properties incl. promoted
  ones, `new self`/`new static`, `#[\Override]`) for analysis scripts.
- **`git_port_base_ref` in `common.sh`** — the pre-port git base, shared by
  `make-patch.sh --local` and the port-safety checks so both judge the same
  diff. It resolves the fork point (the upstream only when it is an ancestor of
  `HEAD`, else the closest of `origin/HEAD`, the other remote branches and the
  nearest tag); see the "`make-patch.sh --local` diffed against an unrelated
  base" entry under Fixed.
- **Port-safety rules in the prompts** (`minimal-port` §0, `full-refactor`,
  `drupal-port-orchestrator`): never remove `ContainerFactoryPluginInterface` from
  a class with `create()` (`QueueWorkerBase`, `BlockBase`, `FilterBase`,
  `ActionBase`, `ConditionPluginBase`, core `PluginBase` do not provide it), never
  drop a still-referenced `use`, never `new static` → `new self`, never "fix" a
  sandbox PHPStan finding by changing semantics (sandbox-only findings are
  documented), symbols newer than the kept core floor only via
  `DeprecationHelper::backwardsCompatibleCall()`, promoted services `protected`
  (never `private`/`readonly`) in serialized classes, `#[\Override]` only when
  true on every declared core.
- **`run-rector.sh --json` gains `rules`** — the sorted rule names from Rector's
  "Applied rules" sections (existing keys unchanged).
- **Port report: optional `port_safety` manifest section** (the checker's JSON)
  rendered as "Port-safety checks"; `config/deprecations.json` explains the
  checker's tags (new `port-safety` / `serialization` categories).
- **`scripts/env/origin-hygiene.sh` — prove drupilot left the origin checkout
  clean.** `--snapshot` records the origin's `git status --porcelain` (or its
  top-level entries outside git) in the hidden state dir keyed by the Drupal root;
  `--check` reports each new untracked entry as drupilot-attributable (`.ddev/`,
  `vendor/`, `node_modules/`, `.phpstan-cache/`, `.drupilot*`, generated config,
  drupilot patches, symlinks escaping the tree) or other, plus tracked changes
  (unexpected for `copy`). Report-only: exit 0, never deletes anything.
  `place-subject.sh` snapshots before placing, `/drupilot-setup` does it for an
  in-place subject, `/drupilot-status` shows a one-line verdict and the port report
  gains an "Origin hygiene" section (or reads a manifest `origin_hygiene` key).
- **`resolve-workspace.sh` JSON gains `residue` and `residual_ddev`** (additive,
  report-only): untracked `.ddev/`, `vendor/`, `node_modules/`, `.phpstan-cache/`,
  `.drupilot/` and out-of-tree symlinks in the subject, and whether the "root" is
  only a leftover module-at-root `.ddev/` sandbox.
- **`ddev-up.sh --json`** prints `{project_dir, project_name, php_version,
  primary_url, drupal_target}` on stdout; `project_name` is the configured one
  when the project already exists.
- **`place-subject.sh --no-exclude`** restores the old verbatim `copy`.
- **`common.sh`: `git_local_exclude DIR PATTERN...`** (idempotent append to the
  repo's local `.git/info/exclude`) and **`symlink_escapes TREE REL`** (portable,
  lexical out-of-tree symlink test).
- **Catalog of Drupal 10 -> 11 breaking signature changes** (`.signature_changes`
  in `config/deprecations.json`, next to the explainer map so both share the
  change-records search and the `[signature:<id>]` explainer entries). Every
  entry was checked against core source on each branch it names and records the
  file it was verified in: `ConfigFormBase::__construct()` +
  `TypedConfigManagerInterface` (optional 10.2, required 11.0),
  `ContentTranslationController::__construct()` + `TimeInterface` (10.3 / 11.0),
  `EntityInterface::getOriginal(): ?static` and `setOriginal()` (11.2),
  `ContentEntityStorageBase::buildRevisionCacheId($id): string` (11.3), and the
  `$cacheability` parameter of `hook_entity_operation()` and
  `hook_entity_operation_alter()` (11.3), each with its fix and Drupal 10 note.
- **`scripts/analysis/scan-signature-changes.sh`** (`--subject DIR [--core-req
  STR] [--core-floor X.Y] [--drupal-root DIR] [--json]`, read-only, no
  toolchain). Flags a direct subclass passing too few arguments to the changed
  constructor, a module method that collides with one core added later (error if
  incompatible or carrying `#[\Override]` below the floor, warning if it silently
  becomes an override), a hook implementation (procedural or `#[Hook]`) that
  requires a parameter older cores never pass, and calls of APIs newer than the
  floor. Severities follow the floor of the declared `core_version_requirement`,
  so a change that is fine for `^11.3` is an error for `^10 || ^11`. Ancestry is
  read from the Drupal root, else from each entry's verified `known_descendants`.
  Exit 3 on error findings. Wired into `/drupilot-assess` (manual items of the
  plan and the effort count), `/drupilot-port` and `/drupilot-refactor` (gate,
  must exit 0), the minimal-port, viability-assessment and full-refactor skills,
  the orchestrator and analyst agents, and `port-report.sh` (manifest key
  `signature_changes`, plus a "Core signature changes" explainer group).
- **`common.sh`: `core_floor_from_requirement`** (`'^10 || ^11'` -> `10.0`,
  `'^10.3 || ^11'` -> `10.3`, `'^11'` -> `11.0`; empty when unreadable).
- **`php-scan.sh` records `SIG`, `PCALL`, `FUNC` and `HOOK`** (method
  visibility/arity/return type, `parent::m()` argument counts, top-level
  functions, `#[Hook]` methods), and now hosts the class index and ancestry
  resolver (`php_scan_index`, `php_scan_extmap`, `php_class_file`,
  `php_class_records`, `php_chain_has`) that `check-port-safety.sh` had inline,
  so both scanners share one implementation (its output is unchanged).
- **Soft-deprecation policy: `DRUPILOT_SOFT_DEPRECATIONS`** (`report` default |
  `defer` | `fix`; `config/defaults.json`, validated non-fatally by
  `preflight.sh`). A deprecation is *hard* when it is removed in a Drupal major
  <= the target major (e.g. `user_roles()`/`user_role_names()`, removed in
  11.0.0) and *soft* when it is removed only in a later one (e.g.
  `user_load_by_name()`, `user_load_by_mail()`, `text_summary()`,
  `check_markup()`, `user_cookie_save()`/`user_cookie_delete()`: deprecated in
  11.4.0, removed from 13.0.0, so they work on every Drupal 11 core). Hard ones
  are always fixed in Phase 1; soft ones are listed (`report`), deferred to
  Phase 2 (`defer`) or fixed (`fix`) only in a way that keeps the declared core
  floor working: directly when the replacement exists there, through
  `DeprecationHelper::backwardsCompatibleCall()` when it exists only on newer
  cores (the `TextSummary` service is 11.4+), deferred otherwise. Phase 2
  removes soft ones too, still respecting the floor.
- **`scripts/analysis/classify-deprecations.sh`** (`[--file F | -] [--subject
  DIR] [--core-req STR] [--core-floor X.Y] [--target-major N] [--policy P]
  [--phase port|refactor] [--json]`, read-only, no toolchain). Reads PHPStan's
  JSON (or its plain-text table) and returns `{policy, blocking, counts,
  symbols, hard, soft, unknown}` with, per item, deprecated-in/removed-in (from
  the message), the replacement, the first core that has it, whether the
  declared core floor has it, the effort and the Phase 1 action
  (`fix`/`fix-guarded`/`report`/`defer`). A deprecation without a readable Drupal
  removal version, or a missing function the catalog does not date, is
  *unknown* and counted as blocking.
- **`lifecycle` catalog in `config/deprecations.json`** for the classifier:
  replacement, `replacement_since`, effort and removal facts for the eight
  functions above, each checked against core source on 10.3.x-12.0.x and the
  installed 11.4.8 core (PHPStan reports a removed function only as
  "Function user_roles not found.", without versions). Explainer entries for
  them too (groups "Soft deprecations" and "Removed APIs").
- **Soft deprecations in the reports.** `port-report.sh` renders a "Soft
  deprecations (policy: X)" table (symbol, deprecated in, removed in, effort,
  occurrences, action) from the new optional manifest key `soft_deprecations`;
  the viability report template splits the PHPStan count into hard / soft /
  unknown and adds the same table. Wired into the minimal-port,
  viability-assessment and full-refactor skills, the orchestrator and analyst
  agents and `/drupilot-port` / `/drupilot-assess`.
- **Project PHPCS ruleset in `run-phpcs.sh`.** It now lints with the subject's
  own `.phpcs.xml` / `phpcs.xml` / `.phpcs.xml.dist` / `phpcs.xml.dist` (PHPCS's
  discovery order), looked up from the subject to the Drupal root, then to its
  git top level, then in the origin checkout of a copy placement. drupilot's
  generated `phpcs.xml.dist` never counts. A ruleset PHPCS cannot load (e.g. it
  references PHPCompatibility, not installed in the test-bed) is probed with
  `phpcs -e` and falls back to `Drupal,DrupalPractice` with a warning. New
  `--ruleset auto|drupilot|PATH` and `--test-version` options, new keys
  `DRUPILOT_PHPCS_RULESET` (default `auto`; `drupilot` restores the old
  behavior) and `DRUPILOT_PHPCS_TEST_VERSION`. `--json` adds a `drupilot` key
  (`ruleset`, `source`, `location`, `fallback_reason`, `test_version`,
  `test_version_source`); `.totals`/`.files` are unchanged. The resolution is
  kept in the hidden state dir (`phpcs-ruleset.json`). New helpers
  `find_phpcs_ruleset`, `phpcs_ruleset_is_drupilot`, `phpcs_ruleset_value`.
- **`scripts/contrib/git-hooks.sh` — the repository's git hooks.** Detects
  GrumPHP (also via `composer.json` `extra.grumphp.config-default-path`), husky,
  lefthook, pre-commit, CaptainHook, `core.hooksPath` and plain `.git/hooks`
  scripts, the commit hooks git would really run, each task's drupilot
  equivalent and the tasks with none (`uncovered`). `--run-equivalents` runs
  phpcs (with the hook's ruleset file), PHPStan (with the hook's level),
  `php -l` on the changed PHP files and `composer validate` through
  `drupal_runner`, plus PHPUnit with `--with-tests`, and records the outcome in
  `hooks-substitution.json`; exit 3 when one fails. `--dry-run` prints the plan.
  New helpers `git_hooks_dir`, `git_active_commit_hooks`.
- **Hook policy in the flow: never normalize `--no-verify`.** The minimal-port,
  full-refactor and drupal-contribution skills, `/drupilot-port`, the
  orchestrator and the contrib-publisher agent check the hooks before a commit,
  let them run, and substitute them only when a hook cannot complete in the
  session, recording which validations replaced it.
- **`guard-contrib` asks before a commit that skips the git hooks.** A
  `git commit` with `--no-verify`, `-n` in a short-option cluster, or
  `git -c core.hooksPath=…` now gets `permissionDecision: "ask"` when the
  repository has an installed pre-commit or commit-msg hook, in every
  contribution mode and in autonomous mode. Quoted messages are ignored
  (`-m "-n"` is not a flag). New key `DRUPILOT_HOOKS_GUARD` (`ask` | `off`),
  validated by `preflight.sh`. The push / Merge Request guard is unchanged.
- **Verification section in `port-report.md`.** Lists the PHPCS ruleset used
  (project, explicit, drupilot default, or the fallback and why, plus the
  testVersion) and the commit hooks (ran normally, or what substituted them and
  what stayed uncovered), from the new optional manifest key `verification`
  (`phpcs_ruleset`, `commit_hooks`) or the state files the scripts write.
- **Core matrix: `scripts/analysis/verify-core-matrix.sh` verifies the Drupal 10
  half of `^10 || ^11`.** The validate loop only ever saw the Drupal 11 test-bed,
  so a kept `^10` stayed "declared, not verified". The new script runs the same
  PHPStan (phpstan-drupal + deprecation rules + every PHPStan extension of the
  test-bed, at its exact versions) and `php -l` against a cached reference core
  per extra leg — the latest 10.x for `^10`, 10.3.x for `^10.3 || ^11`, or an
  explicit `--cores 10.3,11` — built once through `ddev exec composer` in
  `<drupal_root>/.drupilot/cores/` (drupal/recommended-project +
  core-recommended pinned to the leg, plus the test runtime that core's
  `drupal/core-dev` requires; never the host PHP). Each leg is compared with the
  Drupal 11 baseline: an error only one leg has is an incompatibility (e.g.
  "has #[\Override] attribute but does not override any method" on
  `buildRevisionCacheId()`, which only 11.3+ core declares; `RequirementSeverity`,
  a class only 11.2+ ships), while deprecations, contrib classes the reference
  core lacks (`sandbox_missing_dependency`), test-only typing differences and
  phpstan-drupal advisory rules never fail a leg. `php -l` also runs on each
  leg's lowest PHP (its core's minimum or the subject's `require.php` floor) in a
  `php:X.Y-cli` container, which checks the detected PHP floor for real. The
  reference version is frozen in the lockfile (`.verify_cores`) in deterministic
  mode; no network leaves the leg `skipped` (exit 0) and Drupal 10 support
  `declared-not-verified`. `--json`, `--dry-run`, `--refresh`, `--level`,
  `--lint-floor auto|off`; the result persists to `core-matrix.json` with a
  digest of the subject's sources so later readers can tell when it is stale.
  New key `DRUPILOT_VERIFY_CORES` (`auto` | `off` | a leg list), validated by
  `preflight.sh`. Wired into `/drupilot-port` (Step 7b, with a "Drupal 10 check"
  tab on failure), `/drupilot-refactor` while `^10` is kept, the `minimal-port`
  (§6a) and `full-refactor` skills, the orchestrator and `/drupilot-status`.
- **`d10_support: verified-static` and `failed`.** `core-strategy.sh` adds a
  `verify_cores` field (the legs the recommended requirement declares) and points
  its Drupal 10 warning at the matrix. `port-report.sh` reads
  `verification.core_matrix` (or the state file), renders a "Core matrix" section
  and table row, upgrades a `declared-not-verified` manifest to the matrix verdict
  when the result is fresh, and marks a stale one. `make-issue.sh --d10-unverified`
  narrows the remaining task to "run the suite on Drupal 10" when the static
  check passed and adds a "fix the Drupal 10 incompatibilities, or drop `^10`"
  task when it failed (new `--core-matrix FILE`; `d10_verification` in `--json`).
  New `common.sh` helpers `core_verify_legs`, `subject_digest`,
  `core_matrix_file`, `core_matrix_fresh`.
- **Negative controls for new tests (`scripts/tests/negative-control.sh`).** A
  test only proves something once it has been seen to fail. The script undoes
  the production change a test guards (`--revert-to REF --path FILE...`, or a
  minimal `--mutation-patch`), requires the test to go red, restores the files
  and checks them byte for byte with `git hash-object`, then requires it to go
  green: `effective` (exit 0), `ineffective` (exit 4 — the test stays green
  without its change), `error` (exit 1 — the filter ran no test, the restored
  code is not green, or the restore was not identical), exit 2 when the test
  environment is blocked. It backs up and hashes every target before touching
  it, restores from an EXIT/INT/TERM trap, refuses paths under `tests/`, outside
  the subject or in a git conflict, never overwrites a file someone edited during
  the run, and runs PHPUnit with `--no-record` so `last-test.json` and the
  baseline are never touched. `--json`, `--dry-run`, `--label`, `--manifest`.
  Results go to `negative-controls.json` (state dir), into `last-test.json`'s
  `negative_controls` summary and into a "Negative controls" table and
  Verification row in `port-report.md` (an ineffective control is flagged, a
  control on code that changed since is marked stale). The test-adaptation and
  full-refactor skills, the drupal-test-engineer agent and `/drupilot-test` /
  `/drupilot-refactor` now require an effective control for every new test.
  New `common.sh` helpers `negative_controls_file` and
  `negative_controls_summary`.
- **Pre-existing test failures are told apart from regressions.**
  `run-phpunit.sh --baseline` records the suite on the untouched code as
  `test-baseline.json` (exit 0 even when red; `last-test.json` untouched), and
  `--baseline-from-last` promotes the last run (e.g. before a refactor). Every
  later run compares each failing test with it: failed before and now →
  `pre-existing`, passed before → regression, not in the baseline → regression
  unless its whole baseline group crashed. A new preservation verdict,
  `pre-existing-failures`, applies when tests fail but none regressed; the
  record's `baseline` object lists `regressions`, `pre_existing` (with
  `message_changed` when a test now fails differently) and `fixed`, and
  `port-report.md`, `/drupilot-status` and `next-step.sh` report it as not
  green. `/drupilot-port`, the minimal-port skill and the orchestrator take the
  baseline before Rector. `--no-baseline` ignores it for one run. Existing
  verdict values keep their meaning.
- **Per-test results in `last-test.json`.** Each group runs with PHPUnit's
  `--log-junit` (a scratch file under `<drupal_root>/.drupilot/phpunit/`), so the
  record carries `tests` (every executed test with pass/fail/error/skipped and
  the first line of its failure), `group_results`, `executed`, `filter`,
  `recorded_at`, `subject_digest` and `git_head`. New `--no-record` and
  `--result-file FILE` options.
- **Per-module state registry (`scripts/env/state.sh`) and
  `/drupilot-status --all`.** Each module/theme's `state.json` (hidden state
  dir, next to `assess.json`) now carries, besides the stages, a snapshot of
  `effort`, `git` (branch, commit, dirty), `toolchain` (from the lock),
  `tests` (status, preservation, `fresh`), `core_matrix` (verdict,
  `d10_support`, `fresh`), the last `patch`, `origin`/`placement`,
  `ddev_project` and `created`/`updated` (schema version 1, documented in
  README "Per-module state" and `common.sh`). It stays hidden machine state on
  purpose: it survives `git clean` and a rebuilt test-bed, never leaks into a
  patch, and one data dir lets a portfolio view find every record.
  - `state.sh record --stage S [--effort X] [--force]`, `refresh`, `show` and
    `list [--root DIR]... [--registry FILE] [--subject DIR]...`; `show`/`list`
    are read-only, print a table on stderr and JSON on stdout (`--json`), and
    give each subject the `next` step `next-step.sh` recommends.
  - Writers: `run-phpunit.sh` refreshes the test verdict after every recorded
    run (so a red run after a green one is never shown as green),
    `verify-core-matrix.sh` the matrix verdict, `make-patch.sh` the patch
    (`local` / `issue` / `contribution`); `/drupilot-setup`,
    `/drupilot-assess` and `/drupilot-contribute` (and the orchestrator,
    analyst skill) record `setup`, `assessed` and `contributed`.
  - `/drupilot-status --all [dir|registry-file|everything]` tabulates module,
    workspace, stage, effort, preservation, Drupal 10 verdict, branch@commit,
    core, updated and next step; `/drupilot-status` shows the merged record.
  - A module with only pre-registry records (`assess.json`, `last-test.json`)
    is still listed by `--root`/`--subject`; an assessment on file backfills
    the `assessed` stage.
- **`/drupilot-layers` — port a set of modules in dependency order.**
  `scripts/analysis/layers.sh --dir DIR [--json] [--edges all|declared]
  [--dot]` reads every `*.info.yml` `dependencies:` and `composer.json`
  `drupal/*` requirement of a set (a monorepo's `web/modules/custom`, a folder
  of modules), adds the dependencies the code really uses, and orders the set
  topologically. Layer 0 depends on nothing in the set, and a dependency cycle
  stays together in one layer.
  - Undeclared dependencies are found by scanning `Drupal\X\` classes, `@id`
    services, routes, libraries, plugin ids and config dependencies against what
    the other modules define.
  - Each undeclared dependency gets a proposed entry, with its `file:line`
    evidence: `<project>:<module>` for a module of the set, `drupal:<module>`
    for core, `<module>:<module>` for contrib (flagged "verify the project").
  - A use guarded by `moduleExists()`, `config/optional` or `@?service` is
    optional: it is not proposed and does not order the layers.
  - The `early` list names the modules whose declared dependencies alone would
    have them ported too early.
  - It saves `layers.json` (hidden state) and `layers.md` (`.drupilot/`).
  - The command: `plan` (read-only) presents all of this. `run` ports one
    layer, one module at a time, through the orchestrator's normal flow, with
    autonomy respected: no confirmations in autonomous mode, never a push or a
    contribution, never an `info.yml` edit without confirmation.
  - `scripts/analysis/layer-report.sh --dir DIR [--layer N]` writes the
    consolidated `layer-N-report.md`. It has one row per module (stage, effort,
    preservation, Drupal 10 verdict, hygiene, undeclared dependencies, patch,
    port report), read from the per-module registry, which still finds a module
    after a `move` placement.
  - A loose set chooses one test-bed per module or one shared test-bed
    (`DRUPILOT_LAYERS_SANDBOX`). A set inside a Drupal root is always ported in
    place.
  - `state.sh record|refresh --portfolio DIR --layer N` stores
    `portfolio: {dir, layer}` in the module's `state.json`.
- **Pre-existing extension hygiene lint.**
  `scripts/analysis/lint-extension-metadata.sh --subject DIR [--json]
  [--checks ...] [--set-dir DIR]` checks the subject and its submodules. It
  reports and never fixes, always exits 0, and saves `metadata-lint.json` in
  the subject's state dir. Checks:
  - `config-schema`: own config without a `config/schema` key. Exact keys and
    trailing wildcards are matched the way core's
    `TypedConfigManager::getFallbackName()` resolves them.
  - `plugin-schema`: Block/Condition/Filter/FieldFormatter/FieldWidget settings
    without their `block.settings.<id>` / `condition.plugin.<id>` /
    `filter_settings.<id>` / `field.*.settings.<id>` schema.
  - `configure-route`: a `configure:` route no routing file defines (core's
    modules page drops the link silently). It suggests the closest route.
  - `services-class`: an orphan or wrong-case service class (error).
  - `services-arity`: `arguments:` outside the constructor's [required, total].
    Too few is an error; too many is a warning, since PHP ignores the extras.
    Constructors are followed up parents inside the subject.
  - `submodule-core-req`: a nested `info.yml` that does not admit Drupal 11 (it
    cannot be installed), or that has no key (InfoParserException;
    `package: Testing` is exempt).
  - `undeclared-deps`: shares the scanner with `layers.sh`. Uses of the
    always-enabled core modules (`system`, `user`, `path_alias`: `required:
    true` in core) are not reported, and neither are plugins of a module's own
    plugin type (e.g. `src/Plugin/migrate/` → migrate). `plugin-schema` only
    counts a `defaultConfiguration()`/`defaultSettings()` that returns keyed
    values.
  It is wired in as follows:
  - `/drupilot-assess`, the viability skill (§3.7) and the analyst run it, and
    the viability report gains a "Pre-existing hygiene (not fixed in Phase 1)"
    table. `assess.json` gains `hygiene`. The S/M/L/XL rubric is unchanged.
  - `/drupilot-port` and `minimal-port` run it in the validate loop.
  - `port-report.sh` renders the same table from the manifest's
    `metadata_lint`, or else from the state file, marked stale when the sources
    changed.
  Verified on the legacy_widgets fixture (H22–H28 all reported) and on a new
  9-extension monorepo lab fixture. On the real autologout 8.x-1.4 it reports
  no warning, only two informational migrate-plugin uses.
- **`scripts/analysis/set-core-requirement.sh --subject DIR --requirement C
  [--dry-run] [--json] [--no-tests]`.** Writes `core_version_requirement` into
  the main `info.yml` and every submodule's. It removes `core: 8.x`, adds a
  missing key, and bumps a test module only when the module does not admit
  Drupal 11. It is idempotent and refuses a constraint that admits neither
  Drupal 10 nor 11.
- **Shared helpers.**
  - `common.sh`: `info_yml_value`, `info_yml_dependencies` (block and flow
    lists, constraints stripped), `is_drupal_core_module` and
    `core_requirement_admits <constraint> <major>`.
  - `scripts/lib/ext-scan.sh`: the extension-set scanner (bash + POSIX awk +
    jq, verified with gawk, mawk and busybox awk under bash 3.2).
- **Decision log (`scripts/analysis/log-decision.sh`).** Records, the moment
  it happens, every place a port does not keep a tool's output or does not
  follow the flow, with what and why. Until now these choices only survived in
  hand-written report prose, so a reverted Rector change looked like a kept
  one.
  - Kinds: `rector-revert` (needs `--rule`), `post-port-fix`,
    `script-divergence`, `skip`, `manual-override`, `tooling-deviation`,
    `test-adaptation`, `behavior-change` (with `--review-hint`),
    `preexisting-bug`. `--what` and `--why` are required.
  - Each entry is one JSON line in `<root>/.drupilot/decisions.jsonl` (one log
    per Drupal root, every entry names its subject); `decisions.md` beside it
    is regenerated as a table per module (temp file + `mv`). `--list`,
    `--render`, `--json` and `--dry-run` modes.
  - The minimal-port and full-refactor skills, the orchestrator and test
    engineer agents, and `/drupilot-port` / `/drupilot-refactor` tell the
    agent to log each divergence as it happens.
- **Structured port outcome fields.** The port manifest takes optional
  `rector_rules`, `rector_reversions`, `post_port_fixes`, `preexisting_bugs`,
  `behavior_changes`, `tooling_deviations` and `validation`, so reverted Rector
  rules and post-port fixes aggregate across modules and layers.
  `port_record_json` (common.sh) normalizes them and merges the decision log
  (deduplicated). `port-report.sh` renders a section for each only when it has
  content, so a report from an older manifest is byte-identical.
- **Rector rule counts.** `run-rector.sh --json` adds `rule_hits`
  (`{official: {Rule: files}, digests: {...}}`, from Rector's "Applied rules"
  lines; `{}` when the format is not recognized). An `--apply` that changes
  files keeps it as `rector-rules.json` in the subject's state dir, the
  report's fallback when the manifest has no `rector_rules`.
- **One template for the consolidated layer report.**
  `layer-report.sh` now renders `templates/layer-report.md.tmpl` with fixed
  sections: per-module result, frequent Rector rules with hits and reversions,
  manual changes, post-port fixes, pre-existing bugs, behavior changes to
  review in the PR, tooling and flow deviations, and how it was validated.
  Layer reports used to differ in format from one layer to the next.
  - `--json` keeps every existing key and adds `modules[].port`, an
    `aggregate` object and new totals.
  - `--subject DIR` (repeatable) with `--name LABEL` reports on any set of
    modules, e.g. ported in separate test-beds, without a `layers.json`.
  - `render_template_files` (common.sh) substitutes `{{KEY}}` tokens with file
    contents in one left-to-right pass: values may be multi-line, hold `|`,
    `&` or `\`, exceed the environment's size limit, and are never re-scanned.
- **Learned-pattern catalog (`scripts/analysis/patterns.sh`).** The same
  port failures kept coming back module after module and layer after layer,
  and the lessons lived only in hand-kept FAQs outside drupilot. Each project
  now has one catalog, `<root>/.drupilot/patterns.json` (visible,
  self-gitignored, editable by hand; `DRUPILOT_PATTERNS_FILE` points it at a
  committed file). Each entry holds a detector, the fix that worked, why it was
  needed, its source module/layer and `hits`.
  - Detectors: a POSIX ERE run over the source (`--files` globs,
    `--ignore-case`) and/or a reference to a deterministic rule,
    `port-safety:<check>` (check-port-safety.sh) or `signature:<id>`
    (scan-signature-changes.sh). `add` refuses an invalid ERE, a PCRE
    construct (`\d`, `(?`), an ERE that matches an empty line (it would match
    every line) and an unknown rule.
  - `scan` runs every detector on a subject before it is ported (read-only,
    exit 0; `[pattern:<id>] file:line fix` lines or `--json`). `add` upserts by
    id (`hits` + 1, the module appended to `seen_in`; atomic temp file + `mv`;
    `--dry-run`). `harvest` proposes candidates from the port record
    (reverted Rector changes, post-port fixes). `export` prints the ERE entries
    in `config/deprecations.json` format for upstream (module names only with
    `--with-source`). `list` and `remove` complete it.
  - `patterns_file` (common.sh) resolves one catalog per project: the env/config
    override, then the portfolio recorded in the subject's `state.json` (so a
    `/drupilot-layers` set shares one catalog even with one test-bed per
    module), then the Drupal root's `.drupilot/`, then (no root yet) the
    nearest catalog up to the git toplevel, so a submodule shares its parent's.
  - Flow: `/drupilot-port` (Step 2c scan, Step 8b record), `/drupilot-refactor`
    (Steps 2b and 6b), the minimal-port and full-refactor skills and the
    orchestrator scan before changing code and offer, as a multi-select, to
    record what the port taught. An autonomous run records only detectors it
    checked and lists them. `/drupilot-layers` passes the set's catalog to each
    module and reports what a layer added, so layer N+1 is checked for what
    layer N hit.
  - `port-report.sh` renders a "Learned patterns" section from an optional
    manifest key `learned_patterns {scan, recorded}`. Without it, the report
    is unchanged.
- **`/drupilot-clean` and `scripts/env/clean.sh`.** Test-beds piled up
  DDEV projects and a few hundred MB of Composer trees each, and the only way
  to remove one was a manual `ddev delete` plus `rm -rf`, which with the
  default `move` placement would also have deleted the developer's only
  checkout. The new command removes, by level, the DDEV project (`ddev`:
  `ddev delete -Oy`), the Composer-installed trees (`vendor`, the default:
  vendor/ plus every installer path, never `*/custom`) or the whole derived
  workspace (`workspace`), and keeps the reports, the hidden state and
  lockfile, the local patches and the module's git branches.
  - Default-safe: it prints the plan and acts only after an interactive "yes"
    or `--yes`; `DRUPILOT_ASSUME_YES` and autonomous mode never imply it, and
    without a terminal it only prints the plan. `--dry-run`, `--json`; exit 3
    when a root is refused or an action fails.
  - Ownership: `vendor` and `workspace` act only on a root drupilot built
    (the new `drupilot_testbed` marker in the root's `.drupilot.json`, or a
    pre-marker `<name>-d11[-N]` test-bed whose `DRUPILOT_WORKSPACE_DIR` is
    itself). Any other root allows only `--level ddev --foreign-ok`, with a
    second confirmation.
  - `workspace` first moves a `move`d module back to its recorded origin
    (refused if that path is no longer empty), only unlinks a `symlink`,
    discards a `copy` only when it holds nothing its origin lacks (or with
    `--discard-copies`, keeping its `*.patch` files), copies the test-bed's
    `.drupilot/` reports into the module's own `.drupilot/`, and refuses a
    workspace with its own `.git` or with a module that has no recorded origin.
  - `--all` cleans every test-bed drupilot has state for (plus `--scan DIR`);
    `--core-cache` removes the cached base cores; `--no-ddev` skips
    `ddev delete` when Docker is down.
  - Each module's `state.json` records `environment: {status: "removed",
    level, at}`; `next-step.sh` then recommends `/drupilot-setup`
    (`environment_removed` in its JSON), and `ddev-up.sh` / `place-subject.sh`
    set it back to `ready`.
- **Cached base core for `/drupilot-setup` (`DRUPILOT_CORE_CACHE`).** After a
  fresh `composer create-project` (+ Drush), `ddev-up.sh` stores the tree
  (never `.ddev/`, `settings*.php` or `files/`) under the plugin data dir,
  keyed by PHP target and exact core version, and a later setup of an empty
  root copies it in before `ddev start` (`cp --reflink=auto`, `cp -c` on APFS,
  else a plain copy), then verifies it with `ddev composer install`; a failed
  verification discards the entry and falls back to `create-project`. `auto`
  (default) reuses the lockfile's frozen core version, or the newest entry for
  the same `DRUPILOT_DRUPAL_TARGET` within `DRUPILOT_CORE_CACHE_MAX_AGE_DAYS`
  (7); `locked` only the frozen version; `off` disables it;
  `DRUPILOT_DETERMINISTIC=false` never reuses one. `DRUPILOT_CORE_CACHE_KEEP`
  (3) entries are kept. Measured in the lab (DDEV 1.25.4, Drupal 11.4.8,
  btrfs, warm DDEV Composer cache): `ddev-up.sh` 30 s with `create-project`,
  20 s from the cache. `--json` gains `core_source` (create | cache |
  existing | install) and `core_cache`.
- **Test-bed helpers in `common.sh`:** `testbed_mark`, `testbed_record_subject`,
  `testbed_kind`, `subjects_with_state_under`, `env_status_record`,
  `fast_copy_tree`, `core_cache_dir`, `core_cache_lookup`,
  `core_cache_entries`, `core_cache_prune`.
- **Optional annotation → PHP 8 attribute pass:
  `scripts/analysis/convert-attributes.sh`, also `run-rector.sh --attributes`.**
  Ports needed hand-written Rector configs to convert plugin annotations, because
  `palantirnet/drupal-rector` 0.21.x ships `AnnotationToAttributeRector` but
  configures it in no set. The new pass renders its own config from
  `templates/rector-attributes.php.tmpl` into
  `<drupal_root>/.drupilot/rector-attributes.php` and runs only that rule; the
  default official and digests passes are unchanged.
  - `config/plugin-attributes.json` lists 55 core plugin types with the core
    minor that ships each attribute class and makes its manager discover it,
    verified against drupal/core tags 10.2.0 to 11.3.0: `Action` and `Block`
    10.2; `Condition`, `QueueWorker`, `Filter`, the field, Views, migrate and
    the other plugin types 10.3; `EntityType` / `ContentEntityType` /
    `ConfigEntityType` 11.1; `MigrateSource` 11.2. Annotation names that differ
    from the attribute are mapped (`@MigrateProcessPlugin` → `MigrateProcess`,
    `@SearchPlugin` → `Search`). `CKEditor5Plugin` is listed as unsupported: its
    nested annotation objects are beyond the 0.21.2 rule.
  - `DRUPILOT_ATTRIBUTES_MODE` (`keep`, default, or `strip`; `--mode`). Keep adds
    the attribute next to the annotation, which core keeps reading on older
    cores. Strip removes the annotation, but only for types whose minor is at or
    below the declared core floor; the others keep it and are listed.
    `--raise-floor` strips them too and rewrites `core_version_requirement`
    (`set-core-requirement.sh`) to the new `recommended_requirement` (e.g.
    `^10 || ^11` → `^10.3 || ^11`, `^11.1` with an entity type). Without it the
    pass never raises the floor. `--max-since X.Y`, `--types`, `--floor`.
  - `DRUPILOT_ATTRIBUTE_PLUGIN_TYPES` declares project or contrib plugin types
    (`Annotation=Fully\Qualified\Attribute[@MAJOR.MINOR]`, comma-separated). A
    custom type is converted only when its attribute class exists under the
    Drupal root, and stripped only when a plugin manager references it.
  - Guards: attributes are printed fully qualified, because the 0.21.x rule
    recognises an existing attribute only by its FQCN and would duplicate a
    short imported one on a re-run. A file that already has such an attribute is
    skipped. After `--apply`, a file with a duplicate attribute or a `php -l`
    failure is restored from a pre-run backup. A class constant the annotation
    named relative to its namespace (`type = Drupal\filter\Plugin\FilterInterface::TYPE_…`
    in a `@Filter`) is fully qualified: copied as is, PHP resolves it inside the
    plugin's namespace, PHPStan reports an unknown class and plugin discovery
    fails. Rector runs with `--clear-cache`, because its cache of unchanged
    files ignores rule options and a run after a different mode skipped files.
  - `--json` reports per-type actions, `attribute_floor`, `floor_ok`,
    `recommended_requirement`, `skipped_files`, `restored_files`,
    `qualified_constants` and `rule_hits` for the manifest's `rector_rules`.
  - Flow: `/drupilot-port` Step 6b offers it as an opt-in tab ("Plugin
    attributes", default Skip; skipped in autonomous runs), in keep mode limited
    to the Drupal 10.3 types and with the floor raised explicitly. In
    `/drupilot-refactor` the "PHP 8 attributes" scope runs it in strip mode
    instead of a hand conversion, with an "Attribute floor" tab when a type needs
    a newer core than declared. FLOW.md / FLOW_es.md show both steps.
  - Proved in the lab on the legacy_widgets fixture (Drupal 11.4.8 test-bed):
    the Block, Condition, QueueWorker and Filter plugins get attributes in both
    modes; a re-run is a no-op; PHPStan reports nothing new; the kernel suite
    (9 tests) stays green; and a probe kernel test that discovers each plugin
    through attribute-only discovery fails before the pass and passes after it.
    In strip mode, with the annotations gone, both the suite and the probe stay
    green, including with the entity type converted and the floor at `^11.1`.
- **`core_requirement_raise_floor` in `common.sh`:** raises a
  `core_version_requirement` to a MAJOR.MINOR floor and keeps every higher
  major (`'^10 || ^11'` + 10.3 → `'^10.3 || ^11'`, + 11.1 → `'^11.1'`).
- **A non-interactive contract for wrappers (section 5).** Another skill, a CI
  job or a script driving `claude -p` used to parse the Markdown reports.
  - **`scripts/analysis/port-summary.sh` (new):** one versioned JSON object
    (`schema_version: 1`) with the port's `status` (the stage, or `blocked` with
    `blockers`), `effort`, `files_changed`, `rector_rules`, `reverted_rules`,
    `manual_fixes` (plus the other decision lists), `preservation`, `matrix`,
    `patch` and the report paths. It composes `state.json`, the port manifest,
    the decision log, `last-test.json` and `core-matrix.json`, and never
    invents a value (unknown is `null`). A result computed on sources that
    changed since is shown but never blocks. `--write`/`--output DIR` save
    `port-summary.json`; `--strict` exits 3 when blocked. `port-report.sh`
    refreshes `.drupilot/port-summary.json` next to `port-report.md`.
  - **`DRUPILOT_NONINTERACTIVE=1`:** `tty_readable` reports no terminal, so
    `confirm`/`choose_one` never prompt and take their default (the safe one:
    a push or a destructive clean is never implied, unlike
    `DRUPILOT_ASSUME_YES`). Environment-only.
  - **`--workspace DIR`** on `resolve-workspace.sh`, `ddev-up.sh` and
    `place-subject.sh`: the same as `DRUPILOT_WORKSPACE_DIR`, and the flag wins.
    Without the flag the output is byte-identical to before.
  - **Router flag words** `--no-confirm` (auto mode + no prompts, never
    outward-facing), `--workspace DIR` and `--json` (the final message is the
    `port-summary.sh --json` output). The subject stays the first positional
    word. README "Running under another tool" documents the contract and the
    schema.
- **`preflight.sh --extended` health checks, run by `/drupilot-doctor`
  (section 5).** Report-only rows with `category: "health"` that never change
  `ready` or the exit code: `xmllint` present, the `sed` flavour (info), the
  Drupal root's `phpcs.xml.dist` well-formed (`xmllint --noout`) and its
  `phpstan.neon` free of `drupal_root`, one row per known-good toolchain package
  installed at the root (read from `composer.lock` with jq: no PHP, no DDEV)
  plus `toolchain_combo`, false when the installed set matches a
  `known_broken` entry of `config/toolchain-reference.json`, free disk space
  against the new `requirements.disk_free_min_mb` (5120), and drupilot/DDEV
  residue in the subject's origin checkout (origin-hygiene.sh against its
  baseline, else resolve-workspace.sh's residue scan). `--extended --json` adds
  `extended: true` and a `toolchain` object `{root, installed, known_good,
  match, differs, known_broken}`. New `--subject DIR` picks the module or root
  (default: the current directory). Without `--extended` the output and exit
  codes are byte-identical to before; the SessionStart hook and the command
  gates do not pass it. The doctor shows the installed vs known-good table and
  the `install-toolchain.sh --source reference` repair.
- **Every tabbed choice can be answered in advance with `DRUPILOT_CHOICE_<KEY>`.**
  The variable was documented but no command applied it. Each command now checks
  it before showing a tab, skips the tab when the value is valid, says which
  variable answered it, and remembers the answer in `.drupilot.json` exactly as
  the tab would (for example `DRUPILOT_CHOICE_CORE_TARGET=keep-d10` is saved as
  the core target strategy). It also applies in an autonomous run. Keys cover
  the router intent, PHP target, workspace layout, a hand-edited config, existing
  upstream work, core target, digests rules, plugin attributes, the Drupal 10
  check, learned patterns, the next step, refactor scope and PHPStan level, the
  attribute floor, the patch kind, the contribute mode, the clean level and the
  `/drupilot-layers` tabs. An invalid value is ignored with a warning and the tab
  is asked. The push to Drupal.org, the clean confirmation and what
  `/drupilot-doctor` installs are never pre-answered. The registry is
  `config/choices.json`; the new `scripts/env/choice.sh` resolves a key
  (`--json`, `--persist`) and lists them all (`--list`). The shell fallback
  `choose_one` also ignores a value for a fork that cannot be pre-answered.
- **`DRUPILOT_WANT_REFACTOR` is now a documented setting** (default `false`, in
  `config/defaults.json` and the README). `true` makes the next-step
  recommendation suggest `/drupilot-refactor` right after the port.

### Changed
- **Docs: troubleshooting, a scripts reference and the flow (section 5).**
  README / README_es "Troubleshooting" now opens with a pointer to
  `/drupilot-doctor`'s health checks and adds the macOS bash 3.2 / BSD `sed`
  errors of drupilot <= 0.8.4 (`bad substitution`, `declare: -A`, `invalid
  command code`), FunctionalJavascript sessions refused because Drupal 11.4
  forces `w3c` off without `"w3c":true` (checked in core 11.4.8's
  `WebDriverTestBase::getMinkDriverArgs()`), the `EXECIGNORE` trap of running
  the test-bed's `vendor/bin/composer` through `ddev exec timeout|sh -c`, a
  full disk, and residue in the origin checkout. A new "Scripts reference"
  table lists every script with its purpose. FLOW / FLOW_es show the doctor's
  health checks, the setup scripts, the deterministic gates of the validate
  loop, `port-summary.json`, and a new "Under another tool" diagram (all
  diagrams render with mermaid-cli).
- **The port bumps submodules too.** `/drupilot-port`, `minimal-port` and
  the orchestrator apply the recommended `core_version_requirement` with
  `set-core-requirement.sh` to every nested `info.yml`, not only the main one.
  Before, a submodule stayed on `^8.8 || ^9 || ^10` and Drupal 11 refused to
  install it. The orchestrator's definition of done now requires every nested
  `info.yml` to admit Drupal 11, and its batch context for `/drupilot-layers`
  (portfolio/layer passthrough, per-module `port-report.sh --output`) is
  documented.
- **`next-step.sh` reads the per-module record.** Its JSON adds `effort` and
  `state_file`, and a recorded `assessed` stage counts as assessed. It and the
  other state readers no longer create an empty state dir for a directory they
  only look at (new `project_state_path` / `data_dir_path` helpers).
- **`/drupilot-contribute` and `CLAUDE.md` describe the current hook and Drupal
  10 contracts.** Step 3 of the command now runs `git-hooks.sh --json` before
  committing, lets the hooks run, and allows `--no-verify` only after
  `--run-equivalents` reports `all_green` (recording the substitution), as the
  skill and agent already required. `CLAUDE.md` documents the guard's
  `--no-verify` ask (`DRUPILOT_HOOKS_GUARD`), `verify-core-matrix.sh` and the
  `d10_support` verdicts, the project PHPCS ruleset resolution and
  `git-hooks.sh`, and the DDEV helpers (`ddev_ensure_running_or_host`,
  `ddev_stop_composer`, the `run_with_timeout` caveat).
- **Only hard deprecations count as must-fix work.** The viability assessment
  used to count every PHPStan deprecation message as "must-fix to run on D11",
  which overstated the effort of modules that only use APIs deprecated in 11.4
  (they keep working until Drupal 13). The verdict now counts hard and unknown
  deprecations only, and Phase 1's "no blocking deprecations" means
  `classify-deprecations.sh` reports `blocking: 0`.
- **`check-port-safety.sh` override-attribute uses the signature catalog.** An
  `#[\Override]` on a method the catalog dates above the declared core floor
  (e.g. `buildRevisionCacheId()`, 11.3) is now an error whatever its
  attribution, also for `^11` (floor 11.0), where it used to be skipped or only a
  review warning.
- **Skills document the `#[\Override]` trap and D10-safe signature fixes.** An
  `#[\Override]` on a method that exists only in some of the declared cores is a
  PHP 8.3+ compile-time fatal on the others (Drupal 10 first); constructor
  arguments are forwarded, new hook parameters stay optional, and colliding
  helpers are renamed while the floor is lower.
- **`rector/rector` is an explicit toolchain package** (`.packages.rector`,
  `^2.0 <2.6.2`), so it is installed with a range that excludes the releases that
  break drupal-rector 0.21 and `lock-sync.sh` records its exact version.
- **`ddev-up.sh` uses `ddev composer create-project`** on DDEV >= 1.24.2 (DDEV
  1.25 prints a deprecation warning for `ddev composer create`); older DDEV keeps
  `ddev composer create`. Docs updated to match.
- **The `ddev-environment` skill no longer suggests `envsubst`** (not shipped on
  stock macOS) or hand-written `sed` for rendering templates; it runs
  `render-templates.sh`.
- **`place-subject.sh` copy mode skips local-environment residue** — `.ddev/`,
  `vendor/`, `.drupilot/`, `.drupilot.json`, `.phpstan-cache/`,
  `.drupilot-coverage/` at the top level and `node_modules/` at any depth — and
  drops symlinks whose target escapes the checkout (the origin keeps them). A
  nested `js/vendor/` is still copied. Untracked residue in the checkout is
  warned about for every placement mode.
- **`place-subject.sh` warns when a `symlink` placement points outside the
  Drupal root**: DDEV mounts only the root, so `ddev exec` tooling cannot see the
  subject (verified in the lab).
- **`/drupilot-setup` and the `ddev-environment` skill pass `--name`** to
  `ddev-up.sh` (otherwise the DDEV project is named after the test-bed folder);
  `ddev-up.sh` warns when `--name` is ignored because the project already exists.
- **`make-patch.sh --local` leaves out local-environment residue** (`.ddev/`,
  top-level `vendor/`, `.phpstan-cache/`, `node_modules/` anywhere) when it
  captures untracked files.
- **Patch file names keep the project machine name as-is.** `make-patch.sh`
  (both `--local` and the contribution mode) and `make-issue.sh` used to turn
  underscores into hyphens (`legacy-widgets-port-to-drupal-11.patch`); they now
  follow the Drupal.org convention `[project]-[short-description]-[issue]-[comment].patch`
  with the machine name unchanged (`legacy_widgets-port-to-drupal-11.patch`,
  `legacy_widgets-port-to-drupal-11-123456-3.patch`; the documented example is
  `some_module-some-bug-123456-3.patch`). The issue summary/comment files follow
  (`legacy_widgets-issue-summary.md`). Names without an underscore do not
  change, and the `.git/info/exclude` / `.gitignore` patterns still match. When
  a preview under the old hyphenated name is still next to the module,
  `make-patch.sh --local` warns about it instead of deleting it. New helper:
  `patch_project_slug` in `common.sh`.
- **`post-edit-lint` uses the ruleset `run-phpcs.sh` resolved.** The hook reads
  `phpcs-ruleset.json` and lints with the project's ruleset and testVersion
  when one was recorded and the file has not changed since. It never discovers
  or probes a ruleset itself; otherwise it keeps `Drupal,DrupalPractice`.
- **`run-phpcs.sh` always passes `--runtime-set testVersion`.** The value is
  `<DRUPILOT_PHP_TARGET>-` by default. A ruleset's own
  `<config name="testVersion">` is never overridden, and a testVersion declared
  as a `<property>` inside a `<rule>` is passed through. This avoids
  PHPCompatibility's "trim(): Passing null" failure, and the script warns when
  PHPCS reports a processing error instead of counting it as a violation.
- **`place-subject.sh` records where each subject came from** (origin path,
  placement) under `drupilot_testbed.subjects` in the root's `.drupilot.json`,
  so `/drupilot-clean --level workspace` can move a `move`d checkout back.
- **A rebuilt test-bed honors the lockfile's core version.** In deterministic
  mode, when `ddev-up.sh` has to create the project again for a root whose
  lock already froze a Drupal core release (e.g. after a workspace clean), it
  creates `drupal/recommended-project:<that version>` instead of resolving the
  floating `DRUPILOT_DRUPAL_TARGET`, which could silently move the core.

- **`/drupilot-contribute` remembers the contribute mode** you pick in
  `.drupilot.json`, so the next run pre-selects it, as the README already said.
- **README reorganized.** Quick start keeps only the essential commands and a
  short note on loose checkouts. The reference material moved to its own
  sections: "Workspaces, outputs and state" (loose checkouts and monorepos, the
  `.drupilot/` folder, the decision log, learned patterns, per-module state,
  cleaning up test-beds, and the cached base core, now in its own subsection),
  "Running under another tool" and "Pre-answering tabbed choices". The table of
  contents lists every section and the main subsections, in both languages.
- **The `/drupilot-refactor` scope has named keys** (`attributes`, `di`,
  `strict-types`, `final`, `deprecations`), used in `DRUPILOT_REFACTOR_SCOPE`.

### Fixed

- **`run-phpunit.sh` exited 1 when no Drupal root was found.** The documented
  exit-code convention (and every other test-bed script) treats a missing Drupal
  root as a failed requirement gate, exit 2; `run-phpunit.sh` returned 1, so
  wrappers read it as a usage error and `negative-control.sh` reported an
  inconclusive `error` instead of `blocked`. It now exits 2.
- **README wording.** Both READMEs name `config/port-checks.json` (the
  port-safety checks and their severities) and `config/deprecations.json` in the
  scripts reference, drop the stale "once published" note on the GitHub install,
  and clarify that a stale test result never blocks a port summary;
  `README_es.md` fixes several Spanish spelling and terminology slips.
- **README accuracy (scripts contract and reports).** Both READMEs now say the
  Drupal.org scripts (`find-upstream-issue.sh` / `issue-fork.sh` / `open-mr.sh` /
  `check-prereqs.sh`) take `--project NAME` rather than `--subject DIR`; limit the
  `-h` help claim to `scripts/` (the hooks read JSON on stdin and always exit 0);
  document that a `/drupilot-layers` run writes each module's `port-report.md` /
  `port-summary.json` under `.drupilot/modules/<machine>/`; and narrow the
  "stale result never blocks" note to test and core-matrix results (port-safety /
  signature errors come from the port manifest and still block).
  `README_es.md` uses "capas de portabilidad", "confirmado" and "sobrescribir"
  consistently.
- **README accuracy (flow and verdicts).** Both READMEs now list
  `/drupilot-refactor` before `/drupilot-test` in the Quick start (matching the
  `next-step.sh` ladder); say Phase 2 converts attributes in `strip` mode for a
  `^11` target but `keep` while `^10 || ^11` is deliberately kept; limit the
  `verified-partial` "exit 0" claim to the FunctionalJavascript-without-Selenium
  skip (a group PHPUnit could not execute exits 2); and scope "a viability
  assessment always runs first" to the guided/hands-off flows, adding
  `/drupilot-assess` to the minimal-port use case.
- **A re-run of `/drupilot-refactor` asked the Modernize tab again.** The
  modernization scope you picked is saved in `.drupilot.json`, but the command
  never read it back. A re-run now reuses the remembered scope (or the one set
  with `DRUPILOT_REFACTOR_SCOPE`), skips the tab and says so.
- **A viability threshold set in `.drupilot.json` was not applied.**
  `/drupilot-assess` and the `/drupilot` router now resolve
  `DRUPILOT_VIABILITY_THRESHOLD` the same way as every other setting
  (environment, then `.drupilot.json`, then the default), and the viability
  report's threshold check shows that value.
- **A cached reference core stopped every contrib or custom attribute
  conversion.** The attribute constructor check also reads each reference core
  under `.drupilot/cores` (left there by the core matrix of a module that keeps
  Drupal 10). Those hold core only, so a contrib or custom attribute class (for
  example `web/modules/contrib/foo/src/Attribute/Foo.php`) could not be read
  there and every file of that type kept its annotation with "the constructor
  could not be read". A reference core now only counts for attribute classes
  that ship with core; the test-bed still reads every class.
- **Some outputs still landed inside a monorepo.** For a module or folder of a
  larger repository with no usable Drupal root (a monorepo clone, a folder of
  modules inside another repository), `/drupilot-layers` saved its plan to a
  `.drupilot/` inside the repository (for example
  `web/modules/custom/.drupilot/layers.md`), as did the layer report and an
  assessment run before setup, and `clean.sh --level workspace` copied the
  test-bed's reports and a discarded copy's patches into a `.drupilot/` of each
  module. They were self-ignored, but they were still files in the user's
  repository. These outputs now go to the hidden state dir of that module or
  folder (`<state>/artifacts`); the scripts print the path.
- **The post-edit lint deleted a `use` the port had just added.** During
  Phase 1 the PostToolUse hook runs `phpcbf` after every edit, so a `use` added
  one edit before the code that needs it was removed as unused in between. In
  Phase 1 the hook's `phpcbf` now skips the unused-use sniffs; the validate loop
  (`run-phpcs.sh --fix --fix-scope changed`), which runs after the batch of
  edits, still removes the ones that really are unused. The minimal-port
  reference commands now show that scoped autofix instead of a whole-module
  `phpcbf`.
- **Placing a monorepo module ran the repository's own git hooks.** Reading
  the module out of the origin's last commit for the copy's baseline is a git
  path checkout, which runs the origin's `post-checkout` hook (husky, custom
  scripts), so user code could run and write into the repository during
  placement. That checkout now runs with hooks disabled.
- **Setup steps given a monorepo module could still write into the
  repository.** In a Composer project checkout without installed core that
  carries a committed `.ddev/config.yaml`, `ensure-gitignore.sh`,
  `install-toolchain.sh`, `render-templates.sh` and `lock-sync.sh` resolved
  `--subject` to the repository root, so they edited its tracked `.gitignore`,
  planned `rector.php`/`phpstan.neon`/`phpcs.xml.dist` there and would have run
  `composer require --dev` on the user's `composer.json`. They now resolve the
  subject to the test-bed it is ported in, like the workspace resolver and
  `ddev-up.sh` (and fail cleanly before that test-bed exists);
  `render-templates.sh --subject <origin>` maps a copied module to its copy in
  the test-bed.
- **The core target still claimed Drupal 10 support after raising the floor
  past it.** A module already declaring `^10 || ^11` whose code uses an
  attribute that exists only from Drupal 11 (for example `ContentEntityType`,
  from 11.1) had its requirement raised to `^11.1`, but the recommendation kept
  reporting Drupal 10 as "declared, not verified", a `require.php` floor and a
  "still allows Drupal 10" warning, so the port manifest, the issue text and
  the summary promised Drupal 10 support. The Drupal 10 logic now follows the
  requirement actually recommended: the strategy is `d11-only`, Drupal 10
  support is `n/a`, and the warning says why Drupal 10 cannot be kept.
- **`convert-attributes.sh --raise-floor` could raise the core requirement for
  an attribute it had just undone.** The core floor was computed before the
  checks that restore a file (a duplicate attribute, a `php -l` failure, a
  PHPStan constructor mismatch), so when every file of a type was restored the
  requirement was still raised (for example to `^11.2` for a `MigrateSource`,
  dropping Drupal 10). The floor, the recommended requirement and each type's
  `converted_files` are now recomputed from the files still converted.
- **The Phase 1 autofix reformatted files the port never touched.**
  `run-phpcs.sh --fix` ran `phpcbf` over the whole module, so a minimal port's
  patch also carried trailing commas, removed `use` lines and a missing EOF
  newline in a config YAML from files the port did not change. The new
  `--fix-scope changed` hands `phpcbf` only the files that differ from the
  pre-port git base (the same base as the local patch) plus new files; the
  report pass still covers the whole module, so the untouched files' violations
  stay visible as pre-existing. Without git the autofix is skipped (report
  only). `/drupilot-port` and the minimal-port skill use it; `--fix` alone (the
  refactor phase) still fixes everything.
- **Porting the modules of a monorepo clone left a test-bed inside the
  repository and produced an unusable patch.** A clone of a Composer-based
  Drupal project has no `web/core` (it is gitignored), so it was not
  recognized as a Drupal root and `/drupilot-layers` built the test-bed inside
  the repository (`web/modules/custom-d11`, or `custom/<name>-d11` per module).
  The copied module had no repository of its own, so the local patch was diffed
  against the monorepo and listed the whole module as new files under the
  test-bed path. Now `resolve-workspace.sh` recognizes a **project root without
  installed core** (a `composer.json` requiring `drupal/core-recommended` or
  `drupal/core` with a `web/` docroot; a committed `.ddev/` does not change
  that) and puts one shared test-bed next to the repository,
  `<parent>/<project>-d11`. A module inside any other git repository gets
  `<parent of the repository>/<name>-d11`. A module that is a sub-directory of
  a repository is always copied, never moved out of it, and the copy gets a git
  baseline: its own repository whose first commit is the module as committed in
  the origin. `make-patch.sh --local` then writes the same module-relative
  patch as for a single module, plus `<name>-port-to-drupal-11-repo.patch`
  with paths relative to the repository root (`web/modules/custom/<name>/...`),
  which it checks against the origin commit and which applies at the monorepo
  root with `git apply`. Nothing is written into the origin repository. The
  resolver also reports `layout`, `origin_repo`/`origin_rel`, `shared_root`
  (the test-bed `/drupilot-layers` shares) and warns when an explicit workspace
  lies inside the repository. An in-place port runs on the site's own core:
  the resolver now reports `core_version` and `in_place_ok`, warns when that
  site is still on Drupal 10, and an explicit `DRUPILOT_WORKSPACE_DIR` then
  ports in a Drupal 11 test-bed instead. `ddev-up.sh` follows the resolver for
  every module/theme subject.
- **The setup step that installs the DDEV add-ons could not find the
  project.** `/drupilot-setup` ran `ddev-add-ons.sh` without `--dir`, so run from
  the original checkout of a `copy` placement it stopped with "No DDEV project
  found" (and after a `move` the working directory no longer existed), and
  `--subject <original checkout>` did not find the test-bed either. The setup
  command (and the skill and agent that document the call) now passes
  `--dir <drupal_root>`, and `ddev-add-ons.sh --subject` resolves the project as
  `ddev-up.sh` does: the Drupal root above the subject, the test-bed of a loose
  checkout, or the test-bed that holds a moved-away original path (new
  `subject_project_root` helper). An unsubstituted `<placeholder>` argument is
  refused.
- **`layers.sh --edges declared` replaced the saved porting plan.** It wrote
  over `layers.json`/`layers.md`, and `layer-report.sh` then reported the
  declared-only layering without saying so. A declared-edges run is now saved
  as a variant (`layers-declared.json`/`layers-declared.md`); `layer-report.sh`
  reads the canonical all-edges plan by default, takes `--edges declared` to
  report the variant, recomputes when a saved file was made with other edges,
  and states the mode (`edges` in the JSON, and in the report's header).
- **The metadata lint counted plugins from other copies of the module.**
  The `plugin-schema` check took every plugin with the subject's machine name
  found anywhere in the `--set-dir` (in a shared test-bed: the subject seen a
  second time; with a broad directory: every unrelated copy), so warnings and
  totals were inflated. It now checks only the subject's own plugins; the rest
  of the set still resolves references. The extension scan marks each plugin
  with `own`.
- **`port-summary.sh` could contradict itself.** A recorded `false` (digests
  `applied`/`skipped`, the `fresh` flag of the test run and of the core matrix)
  came out as `null`, and `d10_support` came from the port manifest while the
  blocker came from a newer core matrix, so a summary could say
  `verified-static-above-floor` and be blocked by `d10_support: failed`. A core
  matrix run on the current sources now decides both, and the new
  `d10_support_source` field says which record was used.
- **The core matrix could call a dependency on a sibling module an
  incompatibility.** On a reference core without the sibling module, PHPStan
  reports messages such as `Parameter $x of method Drupal\a\B::f() has
  invalid type Drupal\c\D`; the classifier took the first class in the
  message (the module's own) instead of the missing one, so the finding was
  `incompatible` and the module got `d10_support: failed`. It now reads the
  type the message says is missing (unknown class/interface/trait, invalid
  type, class not found or does not exist, reflection error) and classifies it
  as a missing sandbox dependency.
- **In a shared test-bed every module reported the origin of the last one
  placed.** The origin checkout's baseline was one file per test-bed, so each
  placement overwrote it: `/drupilot-status` showed the wrong origin, the
  hygiene check of the earlier modules had no baseline (`clean: null`), and
  `layer-report.sh` could show another module's Drupal 10 verdict and patch on
  a row. The baseline is now kept per module (an older single baseline is still
  read when it names the same module), `state.sh` falls back to the test-bed's
  own record of each placed module, and `layer-report.sh` matches a row to a
  record by path first and accepts an origin match only for the same module.
- **`/drupilot-status --all` listed only the first module when a test-bed's
  DDEV project was running.** The DDEV status check (`ddev describe`) read
  from its standard input; inside the portfolio loop of `state.sh list` that
  input was the rest of the module list, so the loop ended after the first
  module. Every `ddev`, `docker`, `composer` and version probe in the shared
  helpers now runs with its standard input closed, and so do the `ddev
  describe` in `ddev-up.sh` and the image checks of the core matrix.
- **The recommended core requirement lowered a declared minor floor.** A
  module declaring `^10.3` was recommended `^10 || ^11`, and a module whose
  code uses the Block plugin attribute (core 10.2+) was recommended a floor of
  10.0. `core-strategy.sh` now keeps a declared Drupal 10 minor floor
  (`^10.3` -> `^10.3 || ^11`) and raises the floor to the core minor that ships
  any plugin attribute class the code uses (`^10.2 || ^11` for Block; `^11.1`,
  Drupal 11 only, for an entity type attribute, with a warning). The core
  matrix's default legs now include the declared floor next to the newest 10.x
  (`^10 || ^11` -> 10.0, 10, 11), so an API added after 10.0 fails the 10.0
  leg instead of passing on the newest 10.x; a run that still skipped the floor
  (an explicit `--cores 10,11`) prints `verified-static-above-floor` as a
  warning.
- **The annotation-to-attribute pass could produce attributes that fatal at
  runtime.** The rule copies every annotation key into a named argument, so
  `@MigrateSource(id = "...", source_module = "...")` became a `MigrateSource`
  attribute with a `source_module` argument its constructor does not take, and
  discovery failed with "Unknown named parameter" (`php -l` does not see it).
  `convert-attributes.sh` now reads each attribute class's constructor
  parameters from the test-bed core and from every cached reference core, and
  leaves the annotation alone on a plugin with a key the constructor does not
  take, as Drupal core does for such plugins (`skipped_files`). After
  `--apply`, PHPStan (level 0) also checks the converted files, and a file with
  an error about a converted attribute is restored (`phpstan_check`,
  `restored_files`). A type whose files were all skipped no longer raises the
  recommended core floor.
- **A Rector `--apply` could silently change nothing after another config's
  run.** Rector's file cache is shared by the main `rector.php`, the digests
  ruleset and the attributes pass, and it is not keyed on the rules, so a file
  cached as unchanged by one config was skipped by the next: the apply
  reported "0 file(s) changed" with status ok. `run-rector.sh` now clears the
  cache on every pass, and an `--apply` that changes nothing after a dry-run of
  the same code and `rector.php` announced changes fails (status `error`,
  exit 3; `partial` for the digests pass).
- **The router treated a folder of modules as one subject.** `/drupilot
  web/modules/custom` or "port all these modules" ran (or recommended) the
  single-subject flow; `/drupilot-layers` was reachable only by name.
  `next-step.sh` now returns `next: "layers"` with
  `/drupilot-layers <dir> plan` for a directory that is not an extension, not
  a Drupal root, and holds two or more `*.info.yml`, and the router says so
  for a multi-module request; it also mentions `/drupilot-clean` as the
  off-ladder cleanup.
- **`/drupilot --subject DIR` probed the wrong directory, and a bare
  `/drupilot` left residue.** The router took the subject only as the first
  positional word, so a wrapper's `--subject DIR` reached the load-time
  `next-step.sh` call as the literal `--subject`, and the recommendation was
  computed for `$PWD`. A leading `--subject DIR` (or `--subject=DIR`) is now
  accepted as the subject. The router's Step 2 probe also created
  `<subject>/.drupilot/` and an empty state dir through the creating path
  helpers, like `/drupilot-status` did; it now uses the read-only ones.
- **The macOS CI leg ran the strict ShellCheck gate with whatever Homebrew
  shipped.** The Linux leg pins ShellCheck v0.11.0 because another version
  reports a different warning set; macOS now downloads the same pinned
  release (`darwin.aarch64` / `darwin.x86_64`) instead of `brew install
  shellcheck`, so a new ShellCheck release cannot turn it red on its own.
- **`decisions.md` and `port-summary.json` were written mode 0600.** Both
  went through `mktemp` + `mv`, so unlike the other reports in `.drupilot/`
  (0644) a teammate, a CI artifact upload or a wrapper running as another user
  could not read them. They are now made 0644 before the move, as
  `patterns.json` already was.
- **The layer report dropped the metadata lint of modules not registered
  yet.** `layer-report.sh` read `metadata-lint.json` only for subjects in the
  state registry, so a module linted by a `/drupilot-layers` plan but not
  assessed yet showed hygiene `n/a` and counted 0 errors. It now also reads
  the record of every module of the set where `layers.sh` found it.
- **`/drupilot-clean` could lose work it promises to keep.** At the
  `workspace` level: a `copy` placement was discarded when its HEAD matched the
  origin and its tree was clean, although a copy has its own `.git` — an
  issue-fork branch, an unpushed commit or a stash made in the test-bed was
  deleted with it; it now also requires every local branch, tag and stash of
  the copy to point at a commit the origin has. A root with `.drupilot/`
  reports but no module origin to copy them to lost them while the plan said
  "Always kept"; they now go to the root's hidden state dir
  (`reports-<time>`), shown as a planned action. A `legacy` root (recognized
  only by its `<name>-d11` name and workspace pin, which an existing site
  chosen with `--workspace` also gets) could have its database, Composer
  trees or the whole directory removed; it now needs `--foreign-ok` for
  `ddev`/`vendor`, asks a second time like a foreign root, and is never
  removed at the `workspace` level. A refused or skipped root no longer lists
  actions (the plan showed "delete the DDEV project" under a refused root).
- **The cached base core could overwrite and then delete an existing
  docroot.** `ddev-up.sh` restored the cache whenever the root had no
  `composer.json`, and the clean-root guard lets the docroot through with any
  contents. On a site without Composer laid out as `<root>/web` (or a
  `--dir` / `--workspace` pointing at one) the copy overwrote `web/core`,
  `index.php` and the rest; if `ddev composer install` then failed, the
  rollback ran `rm -rf <root>/web`, deleting custom modules, `settings.php`
  and `sites/default/files`; and on success the root was marked as a drupilot
  test-bed, which a later `/drupilot-clean` treats as disposable. The cache is
  now used only when the docroot is absent or holds nothing but DDEV's
  generated settings files, never over a pre-existing top-level entry; a
  rollback removes only what the copy added and puts the original docroot
  back. A root whose docroot held other files is neither cached nor marked.
- **`/drupilot-status` left residue in the subject it looked at.** Its
  load-time probe resolved `state_dir`, `artifacts_dir` and the lockfile path
  with the creating helpers, so one status call on an untouched module created
  `<module>/.drupilot/` (and an empty state dir) inside the developer's
  checkout, exactly what `origin-hygiene.sh` and the doctor's residue check
  flag. It now uses the non-creating `project_state_path` /
  `project_artifacts_path`; a smoke test runs the probe and `next-step.sh` and
  asserts the tree and the data dir are unchanged.
- **The autonomy backstop missed non-interactive wrapper runs.**
  `guard-contrib.sh` escalated a push or MR command to "ask" only for
  `DRUPILOT_AUTONOMOUS=true`, so a `--no-confirm` / `DRUPILOT_NONINTERACTIVE=1`
  run with `DRUPILOT_CONTRIB_MODE=auto` got "allow", although the router
  promises such a run is as safe as `auto`. `DRUPILOT_NONINTERACTIVE` truthy,
  in the hook's environment or as a prefix of the command (how the router
  passes it), now asks the same way.
- **Undeclared-dependency messages were garbled on bash 3.2 (stock macOS).**
  `lint-extension-metadata.sh` built the message with a `case` inside `$(...)`;
  bash 3.2 ends the substitution at the first pattern's `)`, printed a syntax
  error and put the raw `case` text into the viability and port reports. The
  label is now computed by a plain `case`. The smoke tests now fail a test
  whose script printed a shell-level error (syntax error, unbound variable,
  command not found, ...) on stderr, even when its payload looked right, and
  assert the message text; the `portability` gate rejects a `case` inside
  `$(...)` without leading `(` on its patterns, which `bash -n` cannot see.
- **`patterns.sh add` refused valid EREs with an escaped backslash, such as
  `\\Drupal::`.** The PCRE guard rejected any `\d` / `\D` / `(?` substring, so
  the usual way to match a static `\Drupal::` call (an escaped backslash, then
  `Drupal`) was refused, including three patterns of drupilot's own
  `config/deprecations.json`. An escape now counts only when its backslash is
  not itself escaped (the same for the GNU-escape warning). `patterns.sh list`
  also printed detectors through `@tsv`, which doubles backslashes; it now
  shows the stored ERE verbatim, so it can be copied back into `add`.
- **A tested, contributed or pre-0.9.0 port was sent back to `/drupilot-port`.**
  Once a subject had `state.json`, `phase_reached` accepted a stage only when
  that exact key was in `.stages`, so a subject recorded as `tested` (a
  verified suite run, `state.sh record --stage tested`) or `contributed`
  without a `ported` entry still read as unported, and `next-step.sh` returned
  `port` next to `phase: "tested"`. A port finished by an earlier drupilot,
  whose stage was never recorded, also showed as `assessed` everywhere
  (`next-step.sh`, `state.sh list`, `port-summary.sh`, `layer-report.sh`)
  despite its port manifest and patch. A later stage now implies the earlier
  ones (except the opt-in `refactored`), and the port manifest's `phase`
  (`<state_dir>/port-manifest.json`, written when a port or refactor ends)
  counts as evidence of `ported` / `refactored` in `phase_reached` and in the
  state views, which backfill the stage the same way an assessment backfills
  `assessed`.
- **jq 1.6 (Debian 12, Ubuntu 22.04) no longer breaks preflight, layers and
  the negative-control records.** drupilot declares `jq >= 1.6`, but five jq
  programs used a jq keyword as a variable or a shorthand object key
  (`--arg label` / `$label` in `preflight.sh`, `negative-control.sh`;
  `--arg module` in `patterns.sh add`; `{module, scope}` in `layers.sh`;
  `{test, type, label, ...}` in `negative_controls_summary`), which jq 1.7
  accepts and jq 1.6 rejects as a syntax error. On jq 1.6 `preflight.sh` printed
  an empty check list with every `ready` value false, so each command gate
  and the SessionStart hook reported the environment as not ready; `layers.sh`
  failed with "Could not compute the layers". The variables are renamed
  (`$lbl`, `$mod`) and the keys spelled out (`module: .module`,
  `label: .label`); the output is unchanged. A new `check.sh` gate,
  `jq-compat`, rejects the pattern (opt out per line with
  `# jq-compat-ok` and a reason).
- **`/drupilot-setup` did not restore a missing `vendor/`.** `ddev-up.sh`
  skipped Composer whenever `composer.json` existed, so a root whose `vendor/`
  was gone stayed broken (Rector then died with "vendor/bin/rector is
  missing"). It now runs `ddev composer install` (under
  `DRUPILOT_DDEV_CREATE_TIMEOUT`) when `composer.json` is present but
  `vendor/autoload.php` is not.
- **`/drupilot-status` and the router kept recommending `/drupilot-port` after
  a finished port.** `next-step.sh` treated the port as done only when a
  `<state_dir>/phase` marker existed, and nothing ever wrote it. The two
  readers also disagreed on its words (`refactor` vs `refactored`). New
  per-subject state helpers in `common.sh` (`subject_state_file`,
  `state_get`/`state_set`/`state_set_json`, `stage_rank`,
  `phase_record`/`phase_get`/`phase_reached`) keep a hidden `state.json` with
  the highest stage reached and when each stage was recorded. That stage is
  monotonic; `DRUPILOT_STATE_FORCE=true` allows lowering it. The record also
  keeps the legacy marker in sync. `port-report.sh` records `ported` /
  `refactored` from the manifest's phase. A whole-suite `run-phpunit.sh` run
  with a verified (or partially verified) preservation records `tested`.
  `next-step.sh` and the post-edit hook read the stages, falling back to the
  legacy marker; the hook stays fail-safe.
- **The core matrix corrupted the test-bed's PHPStan setup on its first run.**
  `verify-core-matrix.sh` ran `ddev exec "timeout … composer …"` to build a
  reference core. Under `timeout`, `composer` resolved to the test-bed's own
  `vendor/bin/composer` (drupal/core-dev ships one; the container hides it only
  from the top-level shell, through `EXECIGNORE`). That copy's
  phpstan/extension-installer plugin then rewrote the test-bed's
  `GeneratedConfig.php` with paths into the temporary build dir, and left the
  reference core with the package stub. The test-bed's PHPStan crashed from then
  on, and the Drupal 10 leg ran without phpstan-drupal and reported dozens of
  bogus errors (`d10_support: failed`). Every Composer call now names the
  container's own binary by absolute path (new `ddev_global_composer` helper).
  A new `phpstan_extension_config_problem` check verifies that file in the
  test-bed and in each cached reference core. When it is broken the matrix
  regenerates it with `composer install`, and rebuilds the reference core if
  that is not enough. The rollback `composer install` no longer passes
  `--no-audit`, which `install` does not accept.
- **The preservation verdict counted failures the baseline never really ran
  as pre-existing.** The pre-port baseline runs on the Drupal 11 test-bed, where
  an un-ported `^9 || ^10` module cannot even be installed. Every Functional/JS
  test "failed" there with "module 'x' is incompatible with this version of
  Drupal core", and a crashed Kernel group recorded no test at all. After the
  port, real behavior failures in those tests (for example `Undefined array
  key "Drupal_visitor_autologout_login"`) were all filed as pre-existing, and
  the verdict was `pre-existing-failures` with 0 regressions. Such tests are now
  `not-baselined`, with basis `baseline-not-installable` or
  `baseline-group-crashed`. They are listed in the new `baseline.not_baselined`
  (the changed-message flag is kept) and never count as pre-existing. With no
  regression they make the new verdict `not-verified-unbaselined` (exit 3).
  `--baseline` warns when it records such failures. `port-report.md`,
  `next-step.sh` and the docs name the new bucket.
- **A failed Drupal 11 baseline leg made the Drupal 10 leg "fail".** With no
  baseline, every reference-leg finding counted as an incompatibility, because
  that check ran before the no-baseline check. A reference leg with findings is
  now `skipped`, its reason naming the baseline error, and `d10_support` stays
  `declared-not-verified` (exit 0).
- **The core matrix failed legs on findings PHP tolerates at runtime.** A new
  finding kind, `tolerated`, is reported (counted, listed with `~` in the
  summary and in `port-report.md`) but never fails a leg. It covers
  `arguments.count` with *more* arguments than the callee takes (for example
  the Drupal 11 two-argument `ConfigFormBase::__construct()` call on 10.0.11,
  whose constructor takes one: PHP drops extra arguments to userland code,
  while too few stays incompatible). It also covers `method.void` /
  `staticMethod.void` / `function.void` (for example Symfony 7's
  `SessionInterface::set(): void` result used on the Drupal 11 leg).
- **`render-templates.sh --dry-run --json` reported `restart_needed: false`
  for a testing YAML it would write, replace or upgrade.** The real run then
  said `true`. The dry run now sets `restart_needed` for `would-write` /
  `would-replace` / `would-upgrade` of `.ddev/config.testing.yaml`, so a preview
  announces the `ddev restart` the change will need.
- **The core matrix called a `^10` module "verified-static" after checking only
  the newest 10.x.** A `^10` leg resolves to the latest 10.x (10.6), so a call
  to an API added in 10.1-10.6 passed while 10.0 would fatal, and `--cores
  10.3,11` on a `^10` module printed "verified-static" too. `verify-core-matrix.sh`
  now reports `verified-static` only when a clean leg is the declared floor
  minor; otherwise `d10_support` is the new `verified-static-above-floor`, and
  the JSON adds `d10_floor`, `d10_checked` and `d10_floor_checked`.
  `port-report.md` says the floor was not checked, and `make-issue.sh` keeps a
  "verify the declared Drupal 10 floor" remaining task.
- **A hook's phpcs task could be recorded as passing although its ruleset never
  ran.** An explicit `run-phpcs.sh --ruleset PATH` that PHPCS could not load
  (e.g. it references PHPCompatibility, absent from the test-bed) only warned
  and fell back to `Drupal,DrupalPractice`, so `git-hooks.sh --run-equivalents`
  stored `{kind: phpcs, status: pass}` in `hooks-substitution.json`. An
  explicit ruleset that cannot load is now an error (exit 2); the warn-and-
  fallback stays for auto-detected rulesets, and `git-hooks.sh` marks a phpcs
  run that fell back, or stopped before running PHPCS, as `not-runnable`. A
  phpcs exit 2 from real violations (PHPCS 3 exits 2 for unfixable ones) is now
  `fail` instead of `not-runnable`.
- **`classify-deprecations.sh` dropped hook, service and class deprecations.**
  Only `Call to deprecated <kind> X`, `Function X not found` and `X() is
  deprecated in` were recognized; phpstan-drupal's
  `Function x_foo implements hook_foo which is deprecated in drupal:A and is
  removed from drupal:B` (`deprecatedHookImplementation.*`) and `The "S"
  service is deprecated ...` (`getDeprecatedService.deprecated` /
  `staticServiceDeprecatedService.deprecated`) fell into `other`, so even a
  HARD one never blocked Phase 1; runtime notices (`The X class is deprecated
  ...`, `... without the $x argument is deprecated in drupal:A and it will be
  required in drupal:B`) vanished. These forms are now classified (removal from
  "is removed from" / "will be required in" / "will be removed in" ...), and any
  message or identifier that says "deprecated" but cannot be parsed is
  `unknown` (blocking), never `other`.
- **The hooks guard missed `--no-verify` in common command shapes.** The
  `guard-contrib` parser reset its quote state on every line, so a heredoc
  commit message (`git commit -m "$(cat <<'EOF' ... EOF)" --no-verify`) and a
  backslash-continued flag line skipped the "ask before skipping hooks" check,
  while `echo git commit -n` asked. It now scans the whole command as one
  buffer (quote state across lines, continuations joined) and requires `git` to
  be the segment's command word (after `VAR=value`, `sudo`, `env`, `command`,
  shell keywords ...).
- **`negative-control.sh` kept its state under the physical subject path.**
  It resolved the subject with `cd -P` and keyed `negative-controls.json` and
  the `last-test.json` summary update by it, while `run-phpunit.sh` and
  `port-report.sh` key by the logical path: behind a symlink (symlink placement,
  a symlinked parent) the controls landed in another state dir and the report
  showed "n/a". The logical path now keys the state and is what
  `run-phpunit.sh` receives; the physical one is used only for git and hashes.
- **A killed negative control left mutated production code with no way back.**
  A SIGKILL (e.g. a tool timeout during a long Functional run) skips the
  restore trap; the next control then hashed the mutation as the "original".
  Each backup dir now carries a manifest (index -> path, original and mutated
  hash, pid); a control refuses to start while a dead control's backup exists,
  and the new `--recover` restores every file whose hash is still the recorded
  mutation (leaving anything edited since untouched). The "backup kept"
  message lists the index -> path mapping, and the red/green result temp files
  are removed on every exit path, not only on success.
- **A composer timeout left composer running inside the DDEV container.**
  `run_with_timeout` (GNU `timeout`) only killed the host-side `ddev exec` /
  `ddev composer` client; the process kept running in the web container. After
  a `DRUPILOT_DDEV_CREATE_TIMEOUT` hit, `ddev-up.sh` told the user to delete
  `composer.json`/`vendor/`/`web/` while the orphaned `create-project` kept
  writing them, and `verify-core-matrix.sh` removed a half-built reference core
  that the orphan kept recreating. `ddev-up.sh` now stops the in-container
  composer (new `ddev_stop_composer`) before printing the cleanup advice, and
  `verify-core-matrix.sh` applies its composer limit with the container's own
  `timeout` (the host limit is only a later backstop). `run_with_timeout`
  documents that it does not propagate through `docker exec`.
- **Rector / PHPStan / PHPCS failed instead of using the host toolchain when
  DDEV could not start.** Since the explicit `ddev_ensure_running` start, a
  project with `.ddev/config.yaml` and the Docker daemon down made the analysis
  scripts exit 1, although the `analyze` profile does not require Docker and
  the host `vendor/bin` fallback is documented. They now use the new
  `ddev_ensure_running_or_host`: when DDEV cannot be started and the host has
  `vendor/bin/<tool>` and `php`, they warn and run on the host. PHPUnit, the
  toolchain install and the core matrix still require DDEV.
- **`run-phpunit.sh` stopped recording large suites.** The per-test results
  and the baseline comparison were passed to `jq` as `--argjson` arguments; a
  suite of roughly 1000+ test cases (data sets included) exceeds the kernel's
  per-argument limit (128 KiB), so `jq` failed and, behind `|| true`, nothing
  was written: `last-test.json` kept the previous verdict, `--baseline` wrote an
  EMPTY `test-baseline.json` and still reported success, and `--result-file`
  (read by `negative-control.sh`) came back empty. Those payloads now go to `jq`
  as files (`--slurpfile`); a record that still cannot be built is an error
  (no file is written, `--baseline` exits 1, a green run exits 1) instead of a
  silent skip.
- **`run-phpunit.sh` no longer counts a group that executed no test as
  passed.** PHPUnit exits 0 on "No tests executed!" (e.g. a `--filter` that
  matches nothing in a group); such a group is now `empty`, is not counted in
  `ran`/`passed`, and a run where every group was empty is `not-verified-no-tests`
  instead of `verified`.
- **Rector broke Form API callbacks and Drupal 10 compatibility.** The template
  `rector.php` enabled the whole PHP 8.x level set, whose
  `ArrayToFirstClassCallableRector` turned `[$this, 'method']` under `#ajax`,
  `#submit`, `#validate`, `#element_validate` ... into `$this->method(...)`
  closures (not serializable: cached/AJAX forms fatal),
  `AddOverrideAttributeToOverriddenMethodsRector` added `#[\Override]` against
  the sandbox core only (e.g. `buildRevisionCacheId()`, a parent method only from
  11.3 — a compile-time fatal on Drupal 10 / PHP 8.3+), `ReadOnlyPropertyRector`
  / `ReadOnlyClassRector` made properties readonly (breaks
  `DependencySerializationTrait::__wakeup()`), and `NullToStrictStringFuncCallArgRector`
  added `(string)` casts. These rules are now skipped (class_exists-filtered so the
  config loads on any Rector 2.x); `FunctionFirstClassCallableRector` stays — it
  only rewrites string arguments of PHP built-ins typed `callable`, never a Form
  API array. The template carries `drupilot-template-version: 2`; `run-rector.sh`
  backs up and regenerates a `rector.php` from an older drupilot template, and
  warns when a hand-written one does not skip `ArrayToFirstClassCallableRector`.
- **Doc drift:** the `minimal-port` skill, `/drupilot-port` and the orchestrator
  claimed `Drupal11SetList::DRUPAL_11` was applied; the template uses `DRUPAL_10`
  only.
- **`run-rector.sh` swallowed Rector crashes.** Each pass ran as `... || true`,
  so `[ERROR] Could not detect twig set.` (rector/rector >= 2.6.2 with
  drupal-rector 0.21.2) or a PHP fatal (rector 2.5.2 with PHPStan 2.2.16) was
  reported as "0 file(s) would change", exit 0 — a broken toolchain looked like
  "nothing to port". A pass now only counts when Rector exits 0/2 and prints its
  `[OK]` line; otherwise `--json` reports `status: "error"`, `ok: false` and
  `errors: [{pass, exit_code, message}]`, the installed vs known-good versions are
  printed with the fix, the digests pass is skipped after a crashed official
  pass, and the script exits 3. Successful runs keep exit 0 and their output (plus
  the new `status`/`ok`/`errors` keys).
- **A fresh setup installed a broken toolchain.** The ranges resolved to rector
  2.6.7 + drupal-rector 0.21.2, which cannot run at all; setup now pins the
  known-good set and smoke-tests it.
- **The lock missed `rector/rector` and was never re-synced after the toolchain
  install** (it was only captured by `ddev-up.sh`, before the toolchain existed).
  `install-toolchain.sh` re-syncs it after every install.
- **`run-phpunit.sh` never ran a single test.** It stored the group list in an
  array named `GROUPS`, a bash special variable (the user's group IDs) whose
  assignments bash silently ignores, so the loop iterated over GIDs (`1000 970
  10`), found no `tests/src/1000`, exited 0 and recorded `not-verified-no-tests`
  for every subject — the preservation gate never verified anything. The array is
  now `TEST_GROUPS`, with a self-check that it holds only group names, and the new
  `special-vars` gate keeps the whole class out. On the autologout 8.x-1.4 lab
  subject the Kernel, Functional and FunctionalJavascript suites now really run
  (pre-port: red, `regression`, as the module still declares `^9.2 || ^10`).
- **PHPUnit was never installed, and its absence was reported as a regression.**
  Nothing installed `drupal/core-dev`, which `drupal/recommended-project` does not
  ship, so every group failed with exit 127. `/drupilot-setup` (Step 3c) and the
  `ddev-environment` skill now install `drupal/core-dev` matched to the installed
  core (`core_dev_requirement`, with `-W`). `run-phpunit.sh` detects a missing
  `vendor/bin/phpunit` up front (and treats a PHPUnit exit 126/127 the same way):
  it records `not-verified-blocked` with the reason, prints the exact install
  command, and exits 2 instead of claiming a regression.
- **`run-phpunit.sh` no longer counts an empty test directory as a passing group.**
  A group runs only when `tests/src/<Group>` holds at least one `*Test.php`.
- **The port report no longer claims "the subject ships no tests"** whenever the
  verdict is `not-verified-no-tests`: it says so only when the test run confirmed
  the subject has none, otherwise it names the `--type` scope that held no test
  (and points to `--type all`); `not-verified-blocked` now shows the recorded
  reason.
- **`ddev-add-ons.sh --contrib` aborted on every platform** in the
  recommended-project layout: `sed -i 's#ddev symlink-project#: # ...#'` used `#`
  both as the delimiter and inside the replacement (`unknown option to 's'` on GNU
  sed; BSD sed additionally misreads `-i`). It now uses `sed_inplace` with a `|`
  delimiter, and a failed edit warns instead of aborting the setup.
- **Bash 3.2 (stock macOS) compatibility.** The scripts and hooks used bash 4-only
  syntax, so on `/bin/bash` 3.2 `config_bool` died with `${v,,}: bad substitution`.
  The worst effect: the `guard-contrib.sh` PreToolUse hook crashed before deciding,
  so the "an autonomous run never pushes" backstop never returned `ask`. Fixed by
  replacing every `${x,,}` with `lc` (`common.sh`, `core-strategy.sh`,
  `make-issue.sh`, the three hooks), `declare -A` in `deps-status.sh` with a
  `sort -u`-deduplicated list (same output), and expanding possibly-empty arrays
  with `${arr[@]+"${arr[@]}"}` in `run-phpcs.sh`, `run-phpunit.sh` and
  `install-deps.sh` (a bare `"${arr[@]}"` is "unbound variable" under `set -u`
  before bash 4.4).
- **DDEV add-on detection read a width-truncated table.** `ddev add-on list
  --installed` cuts long names (`ddev-selenium-stand…`), so `ddev-add-ons.sh`
  never saw Selenium and reinstalled it, with a ~47 s `ddev restart`, on every
  run; `lock-sync.sh` never recorded it; and `preflight.sh` always reported the
  Selenium add-on as missing. All three now use `ddev_addons_installed` (JSON
  output). `lock-sync.sh` also captures add-on versions when DDEV is stopped, and
  `preflight.sh` reports the installed Selenium version when it finds a DDEV
  project.
- **The router and `/drupilot-status` always recommended `/drupilot-doctor`.** Their
  load-time `` !`...` `` line passed the literal placeholders `"<ready.analyze>"` etc.
  to `next-step.sh` (a load-time line runs before the model can substitute
  anything), and `next-step.sh` normalized any unrecognized value to `false`. Both
  commands now pass the new `next-step.sh --from-preflight` (alias
  `--ready-from-preflight`), which reads readiness from one `preflight.sh --profile
  all --json` run. `next-step.sh` now treats a non-boolean readiness value as
  *unknown* (warning on stderr, filled from preflight; still `true` if preflight or
  `jq` is unavailable, as documented) instead of `false`; explicit
  `true`/`false`/`1`/`0`/`yes`/`no`/`on`/`off` keep their meaning, and the ladder no
  longer uses the bash 4-only `${x,,}`.
- **`/drupilot-setup` failed to load (Step 4).** Its load-time line ran
  `ensure-gitignore.sh --root "<drupal_root>"` verbatim (exit 1, "Root directory not
  found: `<drupal_root>`"), and even a valid root would have written `.gitignore`
  before the Step 1 gate. It is now a fenced block the model runs with the resolved
  root. `ensure-gitignore.sh` rejects an unsubstituted `<placeholder>` with a clear
  error and gains `--subject DIR` (derives the enclosing Drupal root, or the
  test-bed root `resolve-workspace.sh` targets for a loose subject); `--root` keeps
  precedence and `$PWD` detection is unchanged. `scripts/dev/check.sh`'s
  `bang-lint` gate now passes and is no longer in its known-failing list.
- **`templates/phpcs.xml.dist.tmpl` produced invalid XML.** Its header comment
  contained `--config-set`, and `--` is forbidden inside an XML comment, so any
  bare `phpcs` run at the Drupal root (or an IDE using the ruleset) aborted with
  "Ruleset is not valid". drupilot's own scripts were unaffected because they pass
  `--standard=Drupal,DrupalPractice`. The comment no longer spells out options,
  and now lists all three `installed_paths` that `run-phpcs.sh` registers. The
  `templates` gate of `scripts/dev/check.sh` now passes and is no longer in its
  known-failing list.
- **`templates/phpstan.neon.tmpl` set the deprecated `drupal: drupal_root: web`.**
  phpstan-drupal >= 1.3 ignores it and prints "The drupal_root parameter is
  deprecated" on every run (all versions allowed by `^2.0`). The block is removed;
  the Drupal root is discovered automatically, and findings are unchanged
  (verified with phpstan-drupal 2.2.2). `run-phpstan.sh` points at
  `render-templates.sh --only phpstan --force` when it meets a config generated by
  an older drupilot that still has the parameter.
- **`run-phpstan.sh` discarded PHPStan's stderr and called a crash "found
  issues".** In `--json` mode stderr went to `/dev/null`, so config deprecations
  and crash messages vanished, and since PHPStan exits 1 both for findings and for
  "could not analyse" (invalid config, missing path), a crash with an empty report
  was logged as "PHPStan found issues". stderr is now captured and relayed;
  deprecation notices are surfaced as warnings; a run that produced no report (or
  hit an internal error) exits **3** with the cause, and `--json` then prints
  `{totals: null, files: {}, drupilot: {status: "crashed", crash: [...]}}` instead
  of nothing. Findings still exit 1 and a clean run 0.
- **`post-edit-lint.sh` printed "No such file or directory" on stderr** for every
  edit before a phase was recorded (the redirection error escaped its
  `2>/dev/null`). Harmless, now silent.
- **`make-patch.sh --local` diffed against an unrelated base.** On a local
  branch with no upstream (e.g. one cut from a release tag) it used
  `origin/HEAD`, producing a reverse diff of upstream history (a 43-file,
  3,760-line patch for a one-line port). `git_port_base_ref` now uses the
  upstream only when it is an ancestor of HEAD (merge-base otherwise) and,
  without an upstream, the closest fork point among `origin/HEAD`, the other
  remote branches and the nearest tag (their merge-base when not an ancestor),
  warning whenever it does not use `origin/HEAD` as-is; an explicit `--base`
  that is not an ancestor of HEAD is honored with a warning. A remote-less repo
  keeps the HEAD default. `check-port-safety.sh` shares the same base.
- **The local patch showed up as an untracked file in a nested subject repo**
  (the Drupal root's `.gitignore` does not apply to it). It is now hidden through
  that repo's local `.git/info/exclude` — the filename and location are
  unchanged and the tracked `.gitignore` is never edited. The subject-side
  `.drupilot.json` written by `copy`/`symlink` placement is hidden the same way.
- **`ddev-up.sh` and `run-phpunit.sh` printed the preflight report (and
  `ddev-up.sh` the ddev/composer output) on stdout**, breaking the
  payload-only-stdout rule; it all goes to stderr now.
- **`place-subject.sh` wording:** a `move` removes the original directory; the
  message no longer says it "is now empty". A `move` re-run keyed on the old path
  is also detected when the test-bed comes from `DRUPILOT_WORKSPACE_DIR`.
- Cleared the 12 `shellcheck -S warning` findings with no behavior change: dropped
  the unused `PHP_MIN` (`preflight.sh`) and `PF_RC` (`check-prereqs.sh`), collapsed
  the redundant `drupal/core*|drupal/core-*` pattern (`deps-status.sh`), and
  documented the intentional cases inline (`HAS_*` in `preflight.sh`, the
  compatibility `--ready-test`/`--ready-contribute` flags in `next-step.sh`, the
  runner word-split in `run-phpunit.sh`).
- **`check-port-safety.sh` scanned nothing when the subject was a symlink**
  (`DRUPILOT_PLACEMENT=symlink`): `find` does not descend into a symlinked
  starting point, so the gate reported "0 PHP file(s)" and passed. The subject is
  now scanned (and matched against git) by its physical path; its logical path
  is still used to locate the Drupal root it sits in.
- **A crash of the digests Rector pass failed the whole run and was blamed on the
  toolchain.** A broken upstream `drupal-digests` commit (a rule file without
  `<?php`) made `run-rector.sh --digests` exit 3 with `status: "error"` even
  though the official pass succeeded, printed toolchain-repair advice, and froze
  the broken SHA in the lockfile so every later run crashed the same way. A
  digests-only crash is now `status: "partial"`, `ok: true` (the official result
  stands), `digests_status: "error"` and exit 4, with advice to pin
  `--digests-ref`/`DRUPILOT_DIGESTS_REF` or set `DRUPILOT_USE_DIGESTS_RULES=false`;
  the SHA is frozen only after the digests pass finishes normally. The `--json`
  payload gains `digests_status` and `digests_sha`. Exit 3 now means only that
  the official pass crashed.
- **The Rector crash excerpt dropped the offending class name**: the indented
  continuation lines of a boxed `[ERROR]` message are now joined into it (e.g.
  `Expected an existing class name. Got: "ReplaceDrupalAttachTabledragRector"`).
- **`DRUPILOT_PHP_TARGET` never reached Rector**: the rendered `rector.php`
  always had `->withPhpSets(php83: true)`, so a PHP 8.4 target moved PHPStan,
  PHPCS and DDEV but left Rector on 8.3. The template now uses a `{{PHP_SET}}`
  token that `render-templates.sh` and `run-rector.sh` derive from the target
  through the new `rector_php_set_arg` helper (`8.3` → `php83`, `8.4` → `php84`,
  an unconfirmed `8.5` → `php84` with a warning); `--set PHP_SET=…` overrides
  it. The template marker is now `drupilot-template-version: 3`, so existing
  drupilot-generated copies are backed up and regenerated.
- **Older drupilot `phpstan.neon` / `phpcs.xml.dist` were never healed in an
  autonomous run**: `render-templates.sh` reported them as `differs` (exit 3)
  just like a hand-edited file, and `auto` keeps those. Both templates now
  carry a `drupilot-template-version` marker; a copy with the drupilot header
  but an older (or no) marker is backed up and regenerated without `--force`
  (new status `upgraded`, `would-upgrade` in `--dry-run`). A current-generation
  copy that differs is still treated as hand-edited.
- **Rendered template headers documented their own tokens with the substituted
  values** (`#   2 — analysis level`, `web/modules/custom/foo — the extension to
  check`). The headers of `rector.php`, `phpstan.neon` and `phpcs.xml.dist` now
  describe what is filled in without spelling the tokens.
- **The port-safety serialization check missed every promoted `private` /
  `readonly` property on mawk** (the default awk on Debian 12 / Ubuntu 22.04):
  `php-scan.sh` used a regex interval (`\.{0,3}`) that mawk 1.3.4-20200120
  matches as literal text, so a port that added `private readonly` promoted
  services to a form passed the gate. The pattern no longer uses an interval,
  and the `check.sh` portability gate now rejects regex intervals in awk
  regex literals.
- **`/drupilot auto` (or `next`, `status`, or a natural-language request) broke
  the router's load-time next-step line**: it passes `$1` as `--subject`, and
  `next-step.sh` died with "Subject directory not found: auto". A `--subject`
  that is not a directory now falls back to the current directory with a
  warning, matching the router's own state detection (also covers
  `/drupilot-status`).
- **The port-safety gate passed a port that added `#[\Override]` while the core
  range still includes Drupal 10.** `override-attribute` was a warning even when
  the port introduced it, although both phases forbid adding it then (the parent
  method may exist only on newer cores, and PHP 8.3+ fatals at compile time). A
  port-introduced one is now an error (exit 3); an unattributed one stays a
  review warning and a pre-existing one is still skipped.
- **A `copy` placement dropped files the module ships**: the residue
  exclusions (top-level `vendor/`, `.ddev/`, ..., `node_modules/`, symlinks
  escaping the tree) were applied without checking git, so a module that
  commits a bundled `vendor/` library arrived in the test-bed without it.
  Anything git tracks is now always copied (a tracked escaping symlink is kept
  with a warning); only untracked residue is excluded, the same rule
  `residue_list` already used.
- **`origin-hygiene.sh --check` false positives and misses**: on an origin that
  is not a git checkout, the `.drupilot.json` pointer a copy/symlink placement
  writes on purpose was reported as drupilot residue (`clean: false`); it is now
  listed under a new `expected` field and does not make the origin unclean.
  After a `move`, checking the original (now gone) path reported
  `origin-missing`; the baseline is now found under `DRUPILOT_WORKSPACE_DIR` or
  the `<name>-d11` sibling by its recorded source path, and the moved tree is
  checked.
- **More scripts printed the human preflight report on stdout**: `ddev-add-ons.sh`
  on every run, and `run-rector.sh` / `run-phpstan.sh` / `run-phpcs.sh` /
  `run-upgrade-status.sh` when their gate failed, so a caller parsing `--json`
  got the report instead of a payload. It goes to stderr now, as in
  `ddev-up.sh` and `run-phpunit.sh`.
- **Every FunctionalJavascript test failed to open a browser session** ("No
  nodes support the capabilities in the request"). The rendered
  `.ddev/config.testing.yaml` re-declared `MINK_DRIVER_ARGS_WEBDRIVER` without
  `"w3c":true`; DDEV loads it after the Selenium add-on's config, so it replaced
  the add-on's working value, and Drupal 11.4's `WebDriverTestBase` forces `w3c`
  to false when the value omits it. The template no longer sets the variable
  (the add-on owns it) and only adds `SYMFONY_DEPRECATIONS_HELPER`. It now
  carries `drupilot-template-version: 2`, so `render-templates.sh` upgrades an
  older generated copy on its own (after a backup), and an upgrade now reports
  `restart_needed: true` like a write does. The header no longer prints its own
  substituted Selenium host ("selenium-chrome:4444 is the ... e.g.
  selenium-chrome:4444").
- **Read-only checks started stopped DDEV projects.** `ddev_running` probed with
  `ddev exec true`, which starts a stopped project, so `preflight.sh`,
  `/drupilot-status`, `/drupilot-doctor`, `next-step.sh` and `drupal_runner`
  could bring containers up as a side effect, and `ddev-up.sh` always logged
  "already running — skipping 'ddev start'" for a project it had just woken.
  `ddev_running` now reads the project status from `ddev describe -j` (or
  `docker ps` by the project's labels without jq) and never starts anything;
  the new `ddev_project_status` returns the raw status. The scripts that run the
  toolchain (`run-rector.sh`, `run-phpstan.sh`, `run-phpcs.sh`, `run-phpunit.sh`,
  `run-upgrade-status.sh`, `install-toolchain.sh`) call the new
  `ddev_ensure_running`, which starts a stopped project explicitly and logs it.
- **`ddev-up.sh` could hang for good on `ddev composer create-project`.** The
  step now runs with stdin closed and a wall-clock limit,
  `DRUPILOT_DDEV_CREATE_TIMEOUT` (default 900 s, `0` = no limit, through
  `timeout`/`gtimeout` via the new `run_with_timeout` helper), and stops with
  an actionable error. `ddev start` is a real start of a stopped project, and
  the status is checked again afterwards.
- **`--help` printed far more than the help.** Every script's usage printer
  grepped all `# ` comment lines of the file, so the output carried the
  `# shellcheck source=...` directive, section separators and internal
  comments. A shared `print_usage` helper in `common.sh` now prints only the
  header block between the two `# ====` rules, and every script uses it.
- **The lockfile's `drupilot_version` could not tell which drupilot wrote it.**
  It was set only by `lock-sync.sh` at setup. Every lock write
  (`lock_set`/`lock_set_json`) now refreshes it from `plugin.json`, and
  `lock-sync.sh` adds `drupilot_revision` (new `plugin_revision` helper:
  `git describe --tags --always --dirty`) when drupilot runs from a git
  checkout. A development branch still carries the last released version
  (0.8.4 here) until the release bumps it, so the revision is the field that
  names the exact build. An installed copy drops a stale revision.
- **`run-phpcs.sh` and `run-phpunit.sh` printed `ddev exec`'s red "Failed to
  execute command ...: exit status N"** for every violation or failing test
  run, next to their own verdict. They now run the tool through the new
  `run_dropping_ddev_failure_line` helper, which leaves stdout untouched and
  drops only that wrapper line from stderr. Both scripts still report the exit
  code themselves.
- **A Rector dry run that found changes printed a red "Failed to execute
  command ... exit status 2"** from `ddev exec` on stderr, although exit 2 is
  Rector's normal "changes found" result. `run-rector.sh` drops that wrapper
  line when the run finished normally; a real crash keeps it.

- **README corrections (English and Spanish).** A bare `/drupilot <path>` only
  recommends the next step: the guided port example now uses `full` or a plain
  request, and says it asks for confirmation before starting. The commands table
  shows each command's real arguments (`/drupilot-setup [subject-path] [--php
  X.Y]`, `/drupilot-layers … [--edges all|declared]`, `/drupilot-clean … [--all
  [dir]] … [--core-cache]`, and the others). The test and patch use cases no
  longer pass flags the commands do not accept: `--type`, `--coverage` and
  `--base` are shown as direct script calls. The exit-code legend now lists `4`
  and what each code means. The `verified-partial` test verdict is explained.
  Version notes no longer describe unreleased behavior as a past release.
- **A boolean `false` written in `.drupilot.json` is now honored** instead of
  falling back to the default. For example `"DRUPILOT_DETERMINISTIC": false` or
  `"DRUPILOT_USE_DIGESTS_RULES": false` now turn the feature off, as the string
  `"false"` already did.
- **`/drupilot-clean --level workspace` no longer copies the cached Drupal 10
  reference cores** (`.drupilot/cores/`, about 200 MB each) out of the test-bed
  with the reports. They are a rebuildable cache, so the clean now frees them.
- **The "large refactor" warning uses one rule everywhere.**
  `DRUPILOT_VIABILITY_THRESHOLD` takes `small`, `medium`, `large` or `xl` (the
  S/M/L/XL verdict), and the warning appears only when the verdict is above it:
  with the default `medium`, an M verdict no longer gets the warning in some
  places and not in others.
- **More README corrections (English and Spanish).** By default a loose
  checkout is moved into the test-bed (it was described as left untouched). A
  module inside a repository is never moved, but a `symlink` placement is kept
  and then edits the module in the repository (it was described as always
  copied). A `copy` placement leaves out only untracked residue and symlinks.
  The `.drupilot/` folder lists everything it holds (`port-summary.json`, the
  layer plans, `backups/`, `rector-attributes.php`, `cores/`), and the local
  patch is written next to the module, not there. `DRUPILOT_ASSUME_YES` covers
  the scripts' yes/no confirmations with or without a terminal, takes the
  default of a multi-option choice, and never confirms the `/drupilot-clean`
  deletion. `DRUPILOT_KEEP_D10` applies only while the core target strategy is
  `auto`; `DRUPILOT_CODER_CONSTRAINT` applies only to a fresh toolchain
  resolve. The push/MR guard also asks under `DRUPILOT_NONINTERACTIVE=1`, and
  `DRUPILOT_HOOKS_GUARD` is listed among the hook switches. Not every script
  takes `--subject`; `run-upgrade-status.sh` passes Drush's exit code through;
  the developer gate validates the JSON of `config/`, `hooks/` and
  `.claude-plugin/`; the smoke-test description no longer reads as the full
  list. The attribute conversion and the Drupal 10 verification have their own
  sections, and the table of contents lists them and the eight use cases. The
  Spanish README uses one term for the test-bed ("banco de pruebas") and for
  the known-good toolchain ("verificado").
- **Further README corrections (English and Spanish).** A bare `/drupilot
  <subject>` only recommends the next step unless `DRUPILOT_AUTONOMOUS=true`
  (or `--no-confirm`) is set, which makes it run the whole flow hands-off; the
  Quick start, the commands table, the guided-port use case and the hands-off
  section now say so. The test verdicts are given by their recorded names
  (`verified`, `verified-partial`, `regression`, `pre-existing-failures`,
  `not-verified-unbaselined`, `not-verified-blocked`, `not-verified-no-tests`),
  and the port summary lists them with the ones that block a port. A failing
  test the baseline does not contain counts as a regression, and a missing
  dependency in the baseline also leaves a test not baselined. The Drupal 10
  support values `failed` (a blocker) and `n/a` (no Drupal 10 half) are
  documented. The `tested` stage is recorded after a `verified` or
  `verified-partial` whole-suite run. The exit-code table adds `make-patch.sh`
  (a contribution patch that does not apply is discarded) and
  `run-phpunit.sh --baseline` (nothing ran) to exit `1`. The scripts reference
  lists the shared `lib/` libraries (`common.sh`, `ext-scan.sh`,
  `php-scan.sh`). The contribute examples use a real path
  (`web/modules/contrib/some_module`). The Spanish README fixes several
  translation slips: it no longer turns the staged plan's guarantee into a
  possibility ("aun así"), says what a crashed baseline group is, and uses
  one term each for the baseline, the PHP target and the learned pitfalls.

## [0.8.4] - 2026-06-23

### Fixed
- **`run-rector.sh`: drupilot template now takes precedence over the vendor fallback.**
  The previous priority (`vendor/palantirnet/drupal-rector/rector.php` before the
  template) caused a race condition: if `run-rector.sh` ran after `composer install`
  completed, it would copy the vendor example file — which uses the legacy procedural
  API (`$rectorConfig->sets([…])`) and includes Drupal 8/9 sets not needed for a
  D10→D11 port — instead of the correct drupilot template. Modules set up in that
  window received an incomplete ruleset without any warning.
- **`run-rector.sh`: existing `rector.php` files using the legacy API are automatically
  regenerated.** If a `rector.php` is already present but does not use
  `RectorConfig::configure()`, it is now replaced from the drupilot template instead
  of being left untouched, preventing silent re-runs with an outdated configuration.
  If the template is unavailable in that scenario, the script aborts with an
  actionable error.
- **`rector.php.tmpl`: removed `Drupal11SetList::DRUPAL_11`.** That set does not exist
  in `palantirnet/drupal-rector ^0.21` (the pinned constraint) and belongs to a future
  D12 port, not to porting to D11. Referencing it caused a fatal class-not-found error
  on any sandbox that used the template path. `Drupal10SetList::DRUPAL_10` is the
  correct and sufficient set for a D10→D11 port (covers APIs deprecated in D9/D10
  that are removed in D11).

## [0.8.3] - 2026-06-21

### Fixed
- Align `marketplace.json` `metadata.version` (the marketplace-catalog version) with the released plugin version, so it no longer lags behind the `plugins[]` entry.
- Remove the dangling `[Unreleased]` reference-link from the changelog footer; there is no `[Unreleased]` section between releases, and it is re-added with the next unreleased change.

## [0.8.2] - 2026-06-21

### Changed
- **`FLOW.md` / `FLOW_es.md` diagram wording.** The Phase 1 node now reads "the AI
  **orchestrates** Rector's 3 passes" (was "applies"): passes 1 (official) and 2
  (digests) are run by the deterministic `run-rector` script while the AI reviews
  and decides; only pass 3 (ad-hoc rules / manual fixes) is the AI's own work.
  Added a note on the Drupal-version target per phase — Phase 1 can keep
  `^10 || ^11` or go `^11`-only (Drupal 10 support kept this way is
  declared-not-verified), while Phase 2 is Drupal 11 only (`^11`, new major).

## [0.8.1] - 2026-06-21

### Added
- **README section "What's automatic vs. where the AI decides"** (mirrored in
  `README_es.md`) — documents the split between the deterministic, scripted code
  fixes (official Rector, the frozen digests layer, `phpcbf`, the `PostToolUse`
  hook) and the report-only analyzers (`phpcs`, PHPStan, preflight, detection,
  insight tools), then enumerates where the AI applies judgment and the
  conductor pattern (AI runs a script, reads the result, decides the next),
  including the lone hook exception. Fills a documented gap: the README explained
  the deterministic side well but never stated where the AI acts. Includes a
  **hooks sub-table** framing what a hook is (an automation the harness fires —
  neither the AI nor the user), when each one acts, what it does, and whether its
  output goes to the AI or to the user.
- **`FLOW.md` (mirrored in `FLOW_es.md`)** — a visual, end-to-end Mermaid diagram
  of the flow: which tool runs at each step, where the AI steps in, the two
  porting phases with their result milestones, and the always-on hooks with their
  recipients. `README.md` links to `FLOW.md` and `README_es.md` links to
  `FLOW_es.md` from the architecture section.

## [0.8.0] - 2026-06-20

### Changed
- **Developer-facing outputs now land in the visible `.drupilot/` dir** instead of
  next to the module: `port-report.md` and `viability-report.md` (previously
  written beside the subject or in the hidden state dir) and coverage HTML
  (previously `.drupilot-coverage/` / the hidden state dir) all resolve through
  `project_artifacts_dir()`. The gitignore managed block now ignores `.drupilot/`
  and the local `*-port-to-drupal-11*.patch` previews (closing a leak: those were
  not ignored before and could be committed into a contribution).

### Fixed
- **drupilot's own artifacts can never leak into a contribution patch, even from a
  module's nested git repo.** A loose contrib checkout keeps its own `.git` after a
  `move`, and the Drupal-root `.gitignore` does not reach a nested repo — so the
  `.drupilot/` dir now writes a self-ignoring `.gitignore` (`*`) on creation
  (`project_artifacts_dir`), making it invisible to git in ANY repo it lands in,
  and `make-patch.sh --local` explicitly excludes `.drupilot/`, `.drupilot.json`
  and any `*-port-to-drupal-11*.patch` from the generated diff as a backstop.
- **`resolve-workspace.sh` never silently adopts an unrelated `<name>-d11`.** It
  reuses an existing dir only when it carries a Drupal/drupilot signature
  (`.ddev/config.yaml` or `web/core/lib/Drupal.php`); otherwise it bumps to the
  next free `<name>-d11-N`, so it never runs `ddev`/composer against a directory it
  did not create. `place-subject.sh` is now idempotent on a `move` re-run keyed on
  the (relocated) original path, logs the relocation as `old -> new`, and persists
  a subject-side workspace marker for copy/symlink so a loose re-run reuses the
  same test-bed instead of deriving a fresh sibling.
- **A loose module/theme checkout is no longer scaffolded on top of.** When
  pointed at an extension that is not already inside a Drupal site, `ddev-up.sh`
  used to fall back to `PROJECT_DIR=$PWD` and run `ddev composer create` (or, if
  the module shipped its own `composer.json`, inject the dev toolchain) into the
  module's own directory — intermixing the Drupal scaffold with the module's
  files. It now resolves a sibling test-bed via `resolve-workspace.sh` and leaves
  the checkout pristine until `place-subject.sh` places it.
- **`ddev config` no longer leaves a stray `.ddev/` behind on an aborted create.**
  The "project root is not clean for `ddev composer create`" guard now runs BEFORE
  `ddev config`/`ddev start`, so a dirty root is rejected without first writing a
  `.ddev/` directory into it.
- **`preflight.sh` `analyze` profile now validates the PHP that will actually
  run, not the host's.** The static toolchain (`run-rector`/`run-phpstan`/
  `run-phpcs`) runs through `$(drupal_runner)`, i.e. **inside DDEV** (`ddev exec`)
  whenever the container is up — yet preflight only ever checked the *host* PHP.
  That produced two wrong verdicts: a false "not ready for analysis" when the host
  lacked PHP/Composer but DDEV was up (the toolchain would have run fine via
  `ddev exec`), and a misleading version warning when the host PHP differed from
  DDEV's freely-configurable `php_version`. The `analyze` checks now mirror
  `drupal_runner`: when DDEV is running they validate the DDEV `php_version`
  against the target (Composer is satisfied via `ddev composer`) and surface a
  "realign DDEV to the target" hint on a mismatch; with no running DDEV they fall
  back to the host PHP/Composer checks as before.

### Added
- **Loose-checkout placement is now a real two-script procedure** in the setup
  flow (`/drupilot-setup`, the `ddev-environment` skill and the
  `drupal-port-orchestrator` agent). `resolve-workspace.sh --json` decides WHERE
  the test-bed and subject live (a loose checkout targets a sibling
  `<name>-d11` root, kept pristine; a module already inside a Drupal root reports
  `loose:false` — full back-compat) and `place-subject.sh` places the subject under
  `web/<modules|themes|profiles>/custom/<name>` after Drupal is created, replacing
  the old prose that only described moving files by hand. `/drupilot-setup` adds a
  tabbed **"Workspace layout"** decision — Sibling dir + move (recommended) /
  symlink / in-place (legacy), persisted to `DRUPILOT_PLACEMENT`, non-default
  options gated on `autonomous=false`.
- **Single visible `.drupilot/` artifacts directory** at the Drupal root
  (`project_artifacts_dir()` in `common.sh`, override `DRUPILOT_ARTIFACTS_DIR`).
  It is the one place a developer opens to see what a port did: `port-report.md`,
  `viability-report.md`, coverage HTML under `coverage/`, and the local preview
  `*.patch`. It is gitignored, so it can never leak into a contribution. The
  machine-readable cache (`assess.json`, `last-test.json`) and the determinism
  lockfile stay HIDDEN under `$HOME` on purpose — they must survive `git clean`
  and never enter a patch — so only human-facing outputs moved in-tree.
- **Didactic "Drupal 9/10 → 11 changes, explained" section in the port report.**
  `port-report.sh` gained `--changes-log FILE` (defaulting to the captured
  Rector + PHPStan deprecation log in the state dir); it runs that text through
  `explain-deprecations.sh` and renders each recognized change **grouped by
  migration area** (Entity API, Twig 3, CKEditor 5, jQuery UI, Messenger, …) with
  what changed, the fix and a drupal.org change-record link. `deprecations.json`
  entries gained a `category` field for the grouping, and a manifest `manual_edits`
  item may now be an object `{edit, why, change_record}` so manual changes carry
  their rationale into the report. Every field stays optional (renders from
  partial data, never invents).
- **New config keys** — `DRUPILOT_PLACEMENT` (`move`|`symlink`|`copy`, default
  `move`), `DRUPILOT_WORKSPACE_DIR` (default empty = sibling `<name>-d11`) and
  `DRUPILOT_ARTIFACTS_DIR` (default empty = `<root>/.drupilot`).
- **`preflight.sh --deep`** — when DDEV is up, probe the container's real PHP via
  `ddev exec php` instead of reading `php_version` from `.ddev/config.yaml`. Used
  by `/drupilot-doctor`'s full report; the per-command gate and the SessionStart
  hook stay on the cheap config read (no extra `ddev exec` per gate/session).
- **`ddev_php_version()` helper** in `scripts/lib/common.sh` — reads a project's
  configured DDEV `php_version` from the YAML without starting or exec-ing DDEV
  (cheap and safe in gates/hooks). `detect-php.sh` now reuses it instead of
  duplicating the parse.

## [0.7.1] - 2026-06-14

Correctness fixes from testing the v0.7.0 insight tools against real contrib
modules (file_version, amp_video_embed_field_formatter, token, gin, admin_toolbar,
pathauto). The reasoning these tools feed was giving wrong advice in real cases.

### Fixed
- **Core target no longer regresses an already-Drupal-11-compatible requirement.**
  `recommend_core_target` (core-strategy) was rewriting a precise existing
  declaration to a generic range — e.g. `^11.2` → `^11` (dropping the 11.2 minor
  floor) or `^10.3 || ^11 || ^12` → `^10 || ^11` (dropping the future `^12` and the
  10.3 floor). A new `keep-current` resolution keeps the module's declaration
  unchanged when it is already D11-compatible (auto strategy, no BC break); the
  developer can still narrow it via the core-target choice.
- **Version-bump verdict now flags a MAJOR when the port drops a supported core
  major.** Porting `^8 || ^9` (or `^9 || ^10`, `^9.3 || ^10`) to `^10 || ^11` drops
  Drupal 8/9 support — backwards-incompatible for those sites → MAJOR. The old
  check only caught the `d11-only` path, so the common `keep-d10` port was
  under-reported as MINOR.
- **Dependency panel recognizes Drupal core modules.** `deps-status.sh` no longer
  flags core submodules (`field`, `image`, `menu_link_content`, `toolbar`, `path`,
  …) as "no D11 release" blockers; the drupal.org feed's `<error>` / "no release
  history" response is reported as `not-on-drupalorg` (verify) instead of a hard
  blocker, and only a confirmed contrib project without a D11 release counts as a
  blocker. Verified that a genuine blocker (e.g. `amp`) is still caught.
- **Upstream issue search no longer false-positives** on a title that merely
  mentions `core_version_requirement`; the Drupal-11-effort title match is tighter
  (anchored `11` / `d11` / `11.x`).
- **Deprecation explainer no longer mis-flags `parse_url()`** (and similar) as
  `\Drupal::url()`; the pattern is anchored to `\Drupal::url`.

## [0.7.0] - 2026-06-14

Phase 2 — an exhaustive UX/capability overhaul making the port guided, pleasant
and developer-in-control: tabbed decisions at every consequential fork, a
first-class patch decoupled from contribution, visible state (preservation
verdict, what-changed report card, frozen lock), and new insight tools
(dependency D11 panel, upstream issue search, deprecation explainer).

### Added
- **Tabbed-choice primitive `choose_one()`** in `scripts/lib/common.sh` — the
  multi-option sibling of `confirm()`. Labeled options to stderr, chosen value to
  stdout, `DRUPILOT_CHOICE_<KEY>` override (validated against the options), real
  `/dev/tty` selection, and a fail-safe default when there is no terminal. It is
  the script-side fallback for the `AskUserQuestion` tabs the commands use.
- **Per-project preference tier `.drupilot.json`** at the Drupal root, read by
  `config_get` **between** the env override and `defaults.json` (env still wins),
  written by the new `prefs_set()`. This is how in-flow tabbed answers (core
  target, PHP target, refactor scope, contrib mode) persist across runs.
- **`config_enum()`** in `common.sh` (clean error + non-zero on an out-of-set
  value), wired into `preflight.sh` as a **non-fatal** sanity check that warns
  early on a misconfigured `DRUPILOT_CONTRIB_MODE` / `CORE_TARGET_STRATEGY` /
  `REQUIRE_PHP_FLOOR` / `GENERATE_RULES` (env or `.drupilot.json`).
- **`announce_patch()`** presentation helper for a consistent "patch ready + how
  to apply it" summary (stderr only, stdout stays the patch path).
- **`scripts/env/ensure-gitignore.sh`** + `templates/gitignore.tmpl` — idempotently
  ensures the Drupal root's `.gitignore` ignores drupilot's generated artifacts
  (`.phpstan-cache/`, `.drupilot-coverage/`, `.drupilot.json`) via a
  marker-delimited managed block **merged** into any existing `.gitignore` (never
  overwriting the project's own ignores). Called by `/drupilot-setup`.
- **`/drupilot-patch` command** — a first-class, gate-free way to get the port's
  `.patch` **independently of contributing**: offline, no push, no rebase, no
  `contribute` gate. A tabbed choice produces either a plain local-test patch or
  one named with the Drupal.org issue-comment convention (to attach to an issue and
  test now, contributing the Merge Request later). `make-patch.sh --local` now
  accepts `--issue ID [--comment N]` for that issue-comment naming, still produced
  the offline way.
- **Tabbed decision points (`AskUserQuestion`) at the high-value forks.** Added
  `AskUserQuestion` to the relevant commands and surfaced the consequential choices
  as tabs (recommendation pre-selected, persisted to `.drupilot.json`): the router's
  ambiguous-intent (full port / next step / auto), the **core target** in
  `/drupilot-port` (keep D10+11 / D11-only / let drupilot decide, showing the
  `require.php` floor and SemVer bump), the **PHP target** picker in
  `/drupilot-setup` (8.4 recommended / 8.3 safe / 8.5 unconfirmed), the
  **contribute mode** and a **push** tab in `/drupilot-contribute` (show diff /
  push / local patch only / cancel), the **missing-tools** multi-select in
  `/drupilot-doctor`, and an **end-of-stage "what next?"** fork in `/drupilot-port`
  and `/drupilot-refactor`. Outward-facing options are conditioned on
  `autonomous=false`.
- **`scripts/env/next-step.sh`** — the single source of truth for the
  `doctor → setup → assess → port → [refactor] → test → [contribute]` ladder,
  emitting the recommended next step + reason as JSON/human from the per-project
  state (assess/phase/last-test/lock). It takes the readiness booleans the caller
  already parsed from `preflight --json` (no second preflight run).

- **Structured `--json` from the analyzers (reproducible verdict).** `run-phpstan.sh`
  (`--error-format=json`), `run-phpcs.sh` (`--report=json`) and `run-rector.sh`
  (a `{changed_files, files, pass1_files, pass2_files}` summary) now emit machine
  counts on stdout, so the S/M/L/XL assessment verdict and the auto-fixable share
  are derived from real numbers instead of being estimated from the human report.
  The `viability-assessment` skill and `drupal-viability-analyst` agent prefer them.
- **Participatory digests review.** Because the digests layer is unlicensed,
  AI-generated code touching the developer's module, `/drupilot-port` now reviews
  it rule-by-rule (rule → target API/min-version → files), **pre-flags** rules whose
  target API is newer than the kept `^10 || ^11` floor (which would silently raise
  `core_version_requirement`), and offers a tab (Review and pick / Apply all
  unflagged / Skip) with a git-checkpoint suggestion so a disliked pass can be
  dropped. The autonomous default is to skip flagged rules.
- **Port report card (`port-report.sh`).** A new, human-friendly `port-report.md`
  summarizing what the port did and why — core target, `require.php`, PHP target,
  version bump, the **preservation** verdict, the official-rector file count, the
  digests rules **applied vs rejected (with reason)**, manual edits, remaining
  deprecations, what was deferred to Phase 2, and the patch. Rendered from a
  per-port `port-manifest.json` plus the cached assess/test state; every field is
  optional and never invented. `/drupilot-port` and `/drupilot-refactor` write it.
- **Visible reproducibility lock.** `lock_show` / `lock_clear` in `common.sh` let
  the developer inspect (or reset) the frozen toolchain; `/drupilot-status` now
  pretty-prints the whole lock instead of only naming the core/digests SHA.
- **Granular Phase 2 refactor scope.** `/drupilot-refactor` now offers a
  multi-select (attributes / dependency injection / strict types / `final` by
  default / remove-all-deprecations, all pre-selected) plus a PHPStan level pick
  (6/5/4), persisted to `.drupilot.json` (`DRUPILOT_REFACTOR_SCOPE`,
  `DRUPILOT_PHPSTAN_LEVEL_REFACTOR`). It applies only the chosen modernizations and
  reports when the bar was lowered by choice. `make-issue.sh --phase port|refactor`
  makes the generated issue prose match the actual change-set (a refactor no longer
  claims "no behavior change").
- **Dependency Drupal 11 readiness panel (`deps-status.sh`).** Lists the subject's
  contrib dependencies (from `composer.json` + `*.info.yml`) and checks each against
  the drupal.org release-history feed — `ready` / `not-ready` / `not-on-drupalorg` /
  `unknown` (when the network is blocked — never guessed). Surfaces blockers (a dep
  with no D11 release) before the port stalls on them. Wired into the viability
  assessment.
- **Upstream issue search (`find-upstream-issue.sh`).** Before porting a contrib
  project, checks the drupal.org issue queue for an existing Drupal 11 effort
  (best-effort title scan via the api-d7 feed) so the developer can base on existing
  work; always prints the pre-filtered issue-queue URL as the reliable fallback.
  Offered as a tab in `/drupilot-assess`.
- **Deprecation explainer (`explain-deprecations.sh` + `config/deprecations.json`).**
  Annotates each known deprecated symbol in the analyzer output with what changed,
  the modern fix, and a drupal.org change-records link (a deterministic search URL
  keyed by the symbol — never a hardcoded, fabricatable node id). Turns cryptic red
  output into a learning aid; piped into the viability assessment.

### Changed
- **The router and `/drupilot-status` no longer restate the next-step ladder** in
  prose — both call `next-step.sh`, so they can never drift apart. Both also carry a
  standing aside that `/drupilot-patch` produces a patch any time, decoupled from
  contribution. The patch is now surfaced in the `minimal-port` / `full-refactor`
  skills and the `drupal-contrib-publisher` / `drupal-port-orchestrator` agents too.
- **Phase-aware, controllable post-edit lint.** `DRUPILOT_POST_EDIT_LINT`
  (`autofix` default / `report` / `off`) governs the PostToolUse hook, which now
  **states when phpcbf modified a file** (no more silent in-place edits) and, during
  Phase 1, surfaces compatibility ERRORS only — deferring DrupalPractice style
  WARNINGS to `/drupilot-refactor`. `DRUPILOT_SESSION_CONTEXT=off` silences the
  SessionStart summary.

### Fixed
- **Self-review hardening (pre-release).** A code review of the phase-2 diff caught
  and fixed: `next-step.sh` recommending `/drupilot-contribute` as "green" on a
  `none-run` test result (it now reports preservation honestly as not-verified);
  the digests/deprecation explainer's CKEditor entry using a PCRE lookahead that
  POSIX `grep -E` rejects (entry was silently dead); `find_drupal_root` climbing
  past a `docroot: '.'` project nested in a monorepo (it now checks the directory's
  own markers first); the phase-1 lint gate matching ERROR case-insensitively (a
  WARNING whose text said "error" tripped it); `run-rector.sh --json` word-splitting
  file paths containing spaces; and `run-phpunit.sh` reporting full `verified`
  preservation when some test groups were skipped (now `verified-partial`).
- **Drupal root detection for the standard `docroot: web` layout.**
  `find_drupal_root()` returned the docroot (`.../web`) instead of the
  composer/DDEV project root, because a bare `web/core/lib/Drupal.php` matched at
  `web/` before reaching the real root. That made `$ROOT/.ddev/config.yaml`
  checks miss — so the router and `/drupilot-status` thought DDEV was not
  configured and looped recommending `/drupilot-setup` — and broke host-mode
  relative paths (`vendor/bin`, `web/core`, the subject-relative path). Now it
  prefers project-root signals (`.ddev/config.yaml`, `$dir/web/core`) and resolves
  a bare-core docroot to its composer/DDEV parent. Verified across `docroot: web`,
  `docroot: '.'`, and standing-in-root layouts.
- **Autonomy guard.** `hooks/scripts/guard-contrib.sh` now enforces the documented
  promise that an autonomous run (`DRUPILOT_AUTONOMOUS=true`) never performs an
  outward-facing action **on its own**: it asks for human confirmation regardless
  of `DRUPILOT_CONTRIB_MODE`, so an unattended run cannot push/MR even in `auto`
  contribution mode (previously `auto` contribution mode allowed the push outright).
- **Honest test-state record.** `scripts/tests/run-phpunit.sh` now persists a
  `preservation` verdict (`verified` / `regression` / `not-verified-blocked` /
  `not-verified-no-tests`) and an honest `coverage` object (`requested`, `html`,
  `percent: null` — Phase 1 does not compute a coverage figure) in
  `last-test.json`. Reconciled the record name and shape across
  `skills/test-adaptation/SKILL.md` (which called it `tests.json` and claimed an
  unpersisted coverage field) and the `common.sh` lockfile comment.
- **Reliable terminal detection.** `confirm()` (and the new `choose_one()`) now
  test that `/dev/tty` can actually be **opened**, not merely that the node is
  read-permissioned, so in a non-interactive context (Claude Code Bash tool, cron,
  CI) they fall back to the default silently instead of printing a prompt/menu and
  a `/dev/tty` open error.
- Clarified in `config/defaults.json` that `DRUPILOT_PHP_TARGET` (8.3, the
  conservative default floor) is intentionally distinct from
  `php_support.recommended` (8.4, what the setup picker highlights).

## [0.6.0] - 2026-06-14

### Added
- **Issue paperwork generator** for the contribution flow
  (`scripts/contrib/make-issue.sh` + `templates/issue-summary.md.tmpl` /
  `templates/issue-comment.md.tmpl`): since a Drupal.org issue can only be created
  on the web, drupilot now generates ready-to-paste content — the issue **summary**
  (standard Drupal.org template, but for a behavior-preserving port only the
  applicable sections: Problem/Motivation, Proposed resolution, Remaining tasks;
  Steps to reproduce and UI/API/Data-model changes are omitted) and a brief
  **comment** that references the attached patch — plus the recommended values for
  the mandatory fields (**Title**, **Category**, **Priority**, **Version**,
  **Component**, **Assigned**). New env-overridable defaults
  `DRUPILOT_ISSUE_TITLE`/`CATEGORY`/`PRIORITY`/`COMPONENT`/`ASSIGNEE` (Task / Normal
  / Code / self by convention for a D11 compatibility port); Version is derived from
  the base branch (`4.0.x` → `4.0.x-dev`).

- **Honest dual-core compatibility floors.** When a port keeps `^10 || ^11`,
  drupilot no longer *declares* dual support it has not justified:
  - **PHP floor + target compatibility** — new
    `scripts/analysis/detect-php-floor.sh` (a heuristic scan for PHP
    8.2/8.3/8.4-only constructs) answers two symmetric questions: it lets
    `recommend_core_target` set composer `require.php` to the **real** floor the
    code needs (e.g. `>=8.1` for genuine Drupal 10 support) instead of always
    `>=<target>`, and it reports whether the code is **compatible with the Drupal
    11 PHP target** (`php_floor_target_compatible`) — i.e. it warns when the port
    uses a construct newer than the target (e.g. an 8.4 feature with target 8.3,
    which would fatal on Drupal 11/PHP 8.3). The authoritative proof of "runs on
    the target" remains the test suite, which runs inside DDEV on the target PHP
    version. New `DRUPILOT_REQUIRE_PHP_FLOOR` (`detect` default / `target`
    conservative); a lowered floor is flagged best-effort (confirm with
    PHPCompatibility). If the module has **no composer.json**, the unenforceable
    floor is now warned about.
  - **Drupal-minor floor** — a `^10 || ^11` recommendation is reported as
    `declared-not-verified` (mirroring the preservation gate), with warnings to
    raise the minor (`^10.3 || ^11`) or drop to `^11` if the port uses newer APIs
    (escalated when the digests/AI layer is enabled), plus
    `suggested_remaining_tasks`. `make-issue.sh --d10-unverified` carries the
    "verify Drupal 10 compatibility" task into the contribution issue.
  Surfaced in `core-strategy.sh` output and the `minimal-port` skill.

### Changed
- **The contribution patch is now verified to apply cleanly onto the version it
  targets** (`make-patch.sh`): the patch is checked against a throwaway index
  seeded from `origin/BASE`, and in the contribution flow a patch that does not
  apply is **discarded with a non-zero exit** (hard gate) — users must be able to
  apply it before the MR is merged. The offline `--local` preview patch only warns.
- **The Merge Request now carries a brief description and is always accompanied by
  a comment + the verified patch**: `open-mr.sh` gained `--description-file` so the
  generated comment becomes the MR description (and the issue comment), instead of a
  bare link to the issue. The contribution skill, command and the
  `drupal-contrib-publisher` agent were updated accordingly.

## [0.5.1] - 2026-06-13

### Changed
- The `/drupilot` router now **infers intent**: a natural-language port request
  ("port this module to Drupal 11", "upgrade this to D11") runs the full flow via the
  `drupal-port-orchestrator` (mode `full`, guided with confirmations; `auto` if you
  ask for unattended), instead of only recommending the next step. A bare `/drupilot`
  or an exploratory ask ("what's next") still just summarizes and recommends; an
  explicit mode word always wins.

## [0.5.0] - 2026-06-13

### Added
- **Determinism by default** (`DRUPILOT_DETERMINISTIC`, default `true`) with a
  per-project `drupilot-lock.json`: drupilot freezes the resolved Drupal core,
  dev-toolchain versions, the digests commit SHA and the DDEV add-on versions and
  reuses them on later runs, so porting the same module twice converges on the same
  toolchain and result. `DRUPILOT_DETERMINISTIC=false` (escape hatch) resolves
  fresh and refreshes the lock. New `common.sh` helpers (`deterministic_mode`,
  `lock_get`/`lock_set`/`lock_set_json`/`lock_resolve`, `drupilot_lock_file`) and a
  new `scripts/env/lock-sync.sh` (`--json`/`--refresh`/`--dry-run`) that captures
  versions from `composer.lock` and `ddev add-on list`; `ddev-up.sh` and
  `ddev-add-ons.sh` call it. Surfaced in `/drupilot`, `/drupilot-status` and the
  SessionStart hook.
- **Preservation gate by tests**: a port (and a refactor) only counts as done when
  the adapted test suite is green — that green is the evidence the original behavior
  is preserved. Test adaptations may change only the *form* (PHPUnit/Drupal API),
  never *what is verified*; a behavioral failure is a production-code regression to
  fix in code, never a test to relax. With no tests, drupilot states preservation is
  **not verified** and recommends adding them (it does not fabricate them).
  Reinforced in `test-adaptation`, `minimal-port` and `full-refactor`.

### Changed
- Pinned the dev toolchain to its verified ranges in `config/defaults.json`
  (`palantirnet/drupal-rector:^0.21`, `phpstan/extension-installer:^1.0`; the rest
  already matched PROMPT §1). The exact patch versions are frozen by the lock.
- The digests layer keeps `main` as its default ref but is now **reproducible**:
  `run-rector.sh` resolves `main` to a commit SHA, freezes it in the lock, reuses
  it on later runs, and **verifies** the checked-out SHA — recloning instead of
  silently reusing a stale cache. `DRUPILOT_DETERMINISTIC=false` re-resolves the
  live ref.
- Made the model-driven steps objective: a numeric S/M/L/XL viability rubric and
  fixed hard-break greps (`viability-assessment`), concrete uniform refactor rules
  replacing "where appropriate" (`full-refactor`), and an explicit failure
  decision tree + objective stop condition (`test-adaptation`).
- PHPStan uses a project-local `tmpDir` (`.phpstan-cache`) for reproducible cached
  results; `run-phpstan.sh` warns when the level comes from the environment.
- `run-phpcs.sh` auto-registers the Drupal/DrupalPractice `installed_paths`
  (idempotent) instead of only warning, so results no longer depend on prior setup.

### Fixed
- Non-deterministic file ordering: `discover-tests.sh` and `subject_info_file` now
  sort (`LC_ALL=C`), so the test inventory and the chosen `*.info.yml` are stable
  regardless of filesystem order.
- `run-phpunit.sh` reads the Selenium webdriver host from the generated DDEV YAML
  instead of hardcoding `selenium-chrome`, and writes a machine-readable
  `last-test.json` (per-group result + any documented JS skip).

## [0.4.0] - 2026-06-13

### Added
- Reasoned **Drupal core compatibility target** decision, replacing the static
  `DRUPILOT_KEEP_D10` binary. New `scripts/analysis/core-strategy.sh`
  (`--subject DIR [--phase port|refactor] [--bc-break|--no-bc-break] [--json]`)
  and the `recommend_core_target` helper in `common.sh` recommend, with a
  rationale: the `core_version_requirement` (`^11` vs `^10 || ^11`), the composer
  `drupal/core` constraint, the composer `require.php` that choice implies, and a
  SemVer **version-bump verdict** (major/minor/patch). Wired into assess (report +
  `assess.json`), port and refactor, the report/plan templates, and the
  analyst/orchestrator agents.

### Changed
- Core compatibility is now decided by `DRUPILOT_CORE_TARGET_STRATEGY`
  (`auto` default | `d11-only` | `keep-d10`) instead of the boolean
  `DRUPILOT_KEEP_D10` (kept as a legacy override, honored only when set). Policy:
  a port's PHP floor is `DRUPILOT_PHP_TARGET`, so keeping Drupal 10 — which itself
  allows PHP 8.1 — **always** declares composer `require.php: ">=<target>"` so a
  D10 + PHP<target site is blocked at install rather than fataling at runtime;
  `^11` needs none (core enforces its own minimum).

## [0.3.0] - 2026-06-13

### Added
- Hands-off **autonomous mode**: the `auto` mode word (`/drupilot <subject> auto`)
  and the `DRUPILOT_AUTONOMOUS` config key run **setup → assess → port → refactor →
  test** unattended — no initial confirmation, `DRUPILOT_GENERATE_RULES` treated as
  `auto` (unless `off`), the local patch written at the end. It **never** performs
  any outward-facing action (no `git push` / Merge Request / contribute), even in
  `auto` contribution mode; contribution stays an explicit, separate step. Wired
  through the `/drupilot` router and the `drupal-port-orchestrator`, and documented
  in both READMEs (including how it combines with the Claude Code permission mode
  for a fully headless run).
- Local **preview patch**: `scripts/contrib/make-patch.sh --local` writes
  `MODULE-port-to-drupal-11.patch` next to the module (offline, git-only, no rebase),
  including new/untracked files via a throwaway git index so the developer's real
  index is never touched. `/drupilot-port` (and `/drupilot-refactor`) generate and
  refresh it automatically.

### Changed
- The Drupal.org contribution flow now **always** produces a `.patch` alongside the
  Merge Request (`[module]-[short-description]-[issue]-[comment].patch`), not only as
  the legacy fallback for unmigrated projects — it is conventional to attach one to
  the issue. Updated `/drupilot-contribute`, the `drupal-contribution` skill and the
  `drupal-contrib-publisher` agent.
- `make-patch.sh` gained `--local` and `--subject` (auto-detects the machine name
  from the subject directory); the legacy issue/comment flow is unchanged. The local
  mode skips the `contribute` gate (it needs only git, no SSH/PAT).

## [0.2.0] - 2026-06-13

### Added
- `ddev_project_name` helper in `scripts/lib/common.sh`: sanitizes a directory
  basename into a hostname-safe DDEV project name (lowercase, invalid runs → `-`,
  trimmed), with a `drupal-project` fallback.

### Changed
- `templates/ddev-web-environment.yaml.tmpl` is now written to a **separate**
  `.ddev/config.testing.yaml` and reduced to `MINK_DRIVER_ARGS_WEBDRIVER` +
  `SYMFONY_DEPRECATIONS_HELPER` — ddev-drupal-contrib already supplies
  `SIMPLETEST_*`, `BROWSERTEST_*`, `DTT_*` and `DRUPAL_TEST_WEBDRIVER_*`, so the
  fragment now merges cleanly instead of clobbering `SIMPLETEST_BASE_URL`.
- `/drupilot-setup` and the `ddev-environment` skill now document the
  recommended-project subject placement (move the extension into
  `web/modules/custom` after Drupal is created), register all three coder PHPCS
  `installed_paths`, and write the testing env to `config.testing.yaml`.

### Fixed
- `ddev-up.sh` derived the DDEV project name from the directory basename
  verbatim, so a path containing `_`, uppercase or dots (e.g.
  `upgrade-to-d11-file_version`) made `ddev config` fail with "is not a valid
  project name". The name is now sanitized to a hostname-safe label.
- `ddev-up.sh` now detects a non-clean project root (a stray module dir or a
  downloaded tarball) before `ddev composer create` and aborts with actionable
  guidance, instead of letting composer fail cryptically with "is not allowed to
  be present".
- `ddev-add-ons.sh` now disables ddev-drupal-contrib's `symlink-project` hook in
  the recommended-project layout (before the restart, so it never runs) and
  removes the spurious `web/modules/custom/<project>/` symlink dir it would
  otherwise create from the project's `composer.json`/`.ddev`.
- The testing `MINK_DRIVER_ARGS_WEBDRIVER` value broke `ddev start` ("did not
  find expected key") because DDEV serializes `web_environment` values into the
  generated docker-compose wrapped in double quotes WITHOUT escaping the inner
  quotes. The template value is now pre-escaped (`\"` inside YAML single quotes).
- PHPCS setup registered only `coder_sniffer` in `installed_paths`; coder's
  Drupal standard also references `phpcs-variable-analysis` and
  `slevomat/coding-standard`, so `phpcs --standard=Drupal` failed with
  "Referenced sniff ... does not exist". All three are now documented/registered.
- `/drupilot-doctor` and `/drupilot-setup` no longer fail at command load: the
  installer/DDEV step examples were written as `` !`…` `` command injections, so
  Claude Code tried to execute them at load time. The `install-deps.sh` example
  carried the literal `<tools...>` placeholder, which the shell parsed as an
  invalid redirection (`syntax error near unexpected token 'newline'`). These
  three step templates (`install-deps.sh`, `ddev-up.sh`, `ddev-add-ons.sh`) are
  now plain code blocks the model runs via the Bash tool, not load-time
  injections. Only read-only context probes remain as `` !`…` ``.

## [0.1.0] - 2026-06-13

### Added
- Initial release of the drupilot Claude Code plugin.
- Two-phase porting workflow: **Phase 1** minimal compatibility (preserve
  behavior) and opt-in **Phase 2** "Drupal 11 way" refactor.
- Nine slash commands: `/drupilot` (router), `/drupilot-doctor`,
  `/drupilot-setup`, `/drupilot-assess`, `/drupilot-port`, `/drupilot-refactor`,
  `/drupilot-test`, `/drupilot-contribute`, `/drupilot-status`.
- Seven skills and four specialist subagents (port orchestrator, viability
  analyst, test engineer, contribution publisher).
- Requirements **preflight engine** with per-operation gates, and
  `/drupilot-doctor` with a per-platform status table and assisted installation.
- DDEV-based Drupal 11 environment setup: add-ons (`ddev-drupal-contrib`,
  Selenium) and the Composer dev toolchain, configured from templates.
- Static analysis: official `palantirnet/drupal-rector` plus the optional,
  runtime-cloned `dbuytaert/drupal-digests` AI-rule layer (filtered by the
  target `core_version_requirement`), PHPStan and PHPCS.
- Full PHPUnit suite (Unit / Kernel / Functional / FunctionalJavascript) in
  DDEV with Selenium for JS, plus coverage reporting.
- Drupal.org contribution flow: issue fork + Merge Request or legacy patch, in
  `semi` and `auto` modes, with graceful GitLab-API degradation; the PAT is
  never persisted or printed.
- Hooks: SessionStart environment detection, PostToolUse incremental
  `phpcbf`/`phpcs`, and a PreToolUse contribution guard.
- Configuration via `config/defaults.json` with environment-variable overrides;
  PHP target defaults to 8.3 and drives all tuning.
- Bilingual documentation (`README.md` / `README_es.md`) and an MIT license.

[Unreleased]: https://github.com/thebrokenbrain/drupilot/compare/v1.7.2...HEAD
[1.7.2]: https://github.com/thebrokenbrain/drupilot/compare/v1.7.1...v1.7.2
[1.7.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.7.0...v1.7.1
[1.7.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.6.1...v1.7.0
[1.6.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.6.0...v1.6.1
[1.6.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.3.1...v1.4.0
[1.3.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.2.1...v1.3.0
[1.2.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.3...v1.1.0
[1.0.3]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-rc.1...v1.0.0
[1.0.0-rc.1]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.6...v1.0.0-rc.1
[1.0.0-alpha.6]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.5...v1.0.0-alpha.6
[1.0.0-alpha.5]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.4...v1.0.0-alpha.5
[1.0.0-alpha.4]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.3...v1.0.0-alpha.4
[1.0.0-alpha.3]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.2...v1.0.0-alpha.3
[1.0.0-alpha.2]: https://github.com/thebrokenbrain/drupilot/compare/v1.0.0-alpha.1...v1.0.0-alpha.2
[1.0.0-alpha.1]: https://github.com/thebrokenbrain/drupilot/compare/v0.9.2...v1.0.0-alpha.1
[0.9.2]: https://github.com/thebrokenbrain/drupilot/compare/v0.9.1...v0.9.2
[0.9.1]: https://github.com/thebrokenbrain/drupilot/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.8.4...v0.9.0
[0.8.4]: https://github.com/thebrokenbrain/drupilot/compare/v0.8.3...v0.8.4
[0.8.3]: https://github.com/thebrokenbrain/drupilot/compare/v0.8.2...v0.8.3
[0.8.2]: https://github.com/thebrokenbrain/drupilot/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/thebrokenbrain/drupilot/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.7.1...v0.8.0
[0.7.1]: https://github.com/thebrokenbrain/drupilot/compare/v0.7.0...v0.7.1
[0.7.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.5.1...v0.6.0
[0.5.1]: https://github.com/thebrokenbrain/drupilot/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/thebrokenbrain/drupilot/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/thebrokenbrain/drupilot/releases/tag/v0.1.0
