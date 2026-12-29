# Drupal 12

!!! note "Summary"
    Drupal 12.0.0 came out on 2026-12-11, and drupilot 1.1 ports modules and themes to it from any older major:
    Drupal 8 or 9, 10 or 11. Nothing has to be opted into. This page says what is different about a port to
    Drupal 12.

## Ask for it

Name the target in the request or as an argument:

- "port this module to Drupal 12", or `/drupilot --target 12`, or `/drupilot-setup --target 12`;
- `DRUPILOT_TARGET_MAJOR=12`, the way an unattended run takes it.

Drupal 12 is the default target. When nothing names one, a guided setup asks with the **Target major** tab and
recommends it, and an unattended run takes it. The exception is a module inside a Drupal 11 site: drupilot never
upgrades a site, so the default there is Drupal 11, unless the module already admits it.

To stay on Drupal 11, ask for it: "port this to Drupal 11", or "update this to 11.5" for a module already on an older
11.x. See [Updating inside one major](../concepts/upgrade-paths.md#updating-inside-one-major).

## What the plan says

`/drupilot-setup` freezes the [upgrade plan](../concepts/upgrade-paths.md) of the port. For Drupal 12 it gives:

- the declared range `^11.4 || ^12`, so the module keeps Drupal 11.4 and later, the minors with security support. A
  higher floor the module already declares (`^11.5`) is kept. For `^12` alone, answer *Drupal 12 only* in the **Core target** tab or set
  `DRUPILOT_CORE_TARGET_STRATEGY=target-only`;
- the PHP window 8.3..8.5. Drupal 12 needs PHP 8.5, and the floor follows the range;
- the Rector sets of every major on the way, Drupal 8's and 9's included when the code is that old;
- the **core removals**: what your code still takes from core that a major on the way removes. For Drupal 12 that is
  the modules that moved to contrib (Contact, History, Ban, ...), Claro and Olivero, `migrate_drupal`, Backbone and
  Underscore. See [Core removals](../concepts/upgrade-paths.md#core-removals).

`bash "$CLAUDE_PLUGIN_ROOT/scripts/drupilot.sh" plan show` prints it.

A site updates to Drupal 12 from Drupal 11.5. That is a rule for sites, not for your module: one release of the
module with `^11.4 || ^12` serves the site before and after its update.

## The Drupal 12 test-bed

`ddev-up.sh` builds the bed from the toolchain cell `12` (`config/toolchain-reference.json`,
[ADR 0034](../contributing/adr/0034-drupal-12-and-10-targets.md)):

- its own test-bed, `<name>-d12` next to a loose checkout. A site on Drupal 11 is never used in place: drupilot
  never upgrades a site's core, so set `DRUPILOT_WORKSPACE_DIR` to a new directory for a module that lives in one;
- a DDEV `drupal12` project on PHP 8.5;
- **no drush**: Drush 15 supports Drupal 12, but still needs a dev version of another package
  (`composer require drush/drush:^15 chi-teck/drupal-code-generator:^4.2@dev` on a site), and drupilot pins none.
  drupilot installs no site on the bed (the kernel and functional tests install their own), and Upgrade Status, which
  analyses through drush, is skipped;
- `drupal/core` **from source**. Drupal 12's packaged core leaves out its tests, and PHPStan and PHPUnit need them;
- the cell's pinned toolchain, with coder 9 (PHPCS 4) and PHPUnit 12 from `drupal/core-dev`.

## What the port changes

- **Hooks in include files.** Drupal 12 reads procedural hooks only from the `.module`, `.profile`, `.install` and
  `.theme` files. A hook in `<module>.views.inc`, `<module>.tokens.inc` or any other include stops running, with no
  error. The `hook-not-collected` check of `check-port-safety.sh` reports each one, and the port moves it into the
  `.module` file, which every core reads. It also reports `hook_hook_info()` and `hook_module_implements_alter()`,
  which Drupal 12 no longer calls.
- **Cache bins: `invalidateAll()`.** Drupal 12 removes it, and drupal-rector writes `deleteAll()` instead. That is
  right unless the code later reads the invalidated items with `get($cid, TRUE)`: a deleted item is gone. The
  `cache-delete-all` check warns when the port leaves `deleteAll()` next to such a read; tag the items and call
  `Cache::invalidateTags()` there instead.
- **Template variables.** Drupal 12 no longer calls `template_preprocess_HOOK()` by its name, nor loads the `file` and
  `includes` of `hook_theme()`. The page still answers 200, with the template's variables empty, and neither Rector nor
  PHPStan sees it. The `theme-registry` check of `check-port-safety.sh` reports each one, with the theme hooks core
  removed (`block_content_add_list`) and the Views plugins that declare a `theme_file`. The fix that works on
  Drupal 11 too is `'initial preprocess' => 'template_preprocess_HOOK'` in `hook_theme()`, with the function in a file
  the `.module` loads.
- **Leftovers of older majors.** A module that comes from Drupal 9 brings `.once()`, `$.cookie()`, `{% spaceless %}`,
  `{% filter %}` or `{% for … if %}`, the `entity.manager` service and entity queries with no `accessCheck()`. Rector
  and PHPStan report few of them. The `removed-usage` and `entity-query-access-check` checks name each line, so they
  are items of the worklist. `removed-usage` also warns about what depends on your code: Bootstrap 3, which stops with
  an error on jQuery 4, the `teaser` variable of node templates, and `drush.services.yml`, which the Drush of
  Drupal 12 does not read.
- **Theme settings.** Drupal 12 does not run the hooks of `theme-settings.php`: the settings leave the theme's form with
  no error. Move `THEME_form_system_theme_settings_alter()` to the `.theme` file (`hook-not-collected`).
- **Entity list builders.** `getDefaultOperations()` takes a second parameter, required on Drupal 12 only. Rector
  writes it as required, which is a fatal error on Drupal 11: write `?CacheableMetadata $cacheability = NULL`, and
  pass it to the parent (`list-builder-operations`).
- **Plugin managers.** One that names an annotation class and no attribute class throws on Drupal 12
  (`plugin-manager-attribute`). Give it both.
- **Dialog titles.** From Drupal 11.2 on, core writes the title of a dialog as a heading (`h1` in a modal, `h2` in the
  others), so a theme's own rules for `h1` and `h2` change its size and font. No tool sees it: compare an open dialog
  with the old site, and set `.ui-dialog .ui-dialog-title { font: inherit; }` where it must look as before.
- **Table drag.** An element's `#attached` no longer works for `drupal_attach_tabledrag()`, deprecated in 11.5 and
  removed in 13: use the table's `#tabledrag` key (`tabledrag-attach`).
- **Configuration a module installs.** `field.storage.node.body` is not installed by core from 11.3 on, and Drupal 12
  has no `text_with_summary` field type. A module whose `config/install` needs either cannot be installed on a new
  site, though a site that already has them is fine. `config-install-missing` and the core removals report them; giving
  the content type its own field, or requiring the contrib project, is your decision.
- **Modules and themes moved to contrib.** contact, toolbar, search, history, shortcut, the claro, olivero and stable9
  themes and others leave core. A dependency on one of them is a contrib project for a Drupal 12 target, and a site
  whose `composer.json` already requires that project has it: the port then only changes the dependency to
  `<project>:<name>`.
- **PHPUnit attributes.** PHPUnit 12 no longer reads annotations such as `@dataProvider`, `@covers` or `@group`.
  The plan adds Rector's `PHPUnitSetList::ANNOTATIONS_TO_ATTRIBUTES` ahead of the Drupal sets
  ([ADR 0032](../contributing/adr/0032-tests-pass-as-a-plan-set.md)). It adds nothing that changes what a test
  checks. For a range that keeps Drupal 11, `@group` stays next to its attribute.
- **Symfony 8.** drupal-rector's Drupal 12 set adds the types Symfony 8 requires on a constraint validator's
  `validate()`. A Twig extension's methods need their return types too: PHPStan reports those, and they are fixed by
  hand.
- **Core removals** become worklist items for a person:
  - a removed base theme is a decision, a new base theme or the contrib theme, and a hard break until it is made;
  - a removed module with a contrib release that covers your range is a dependency to rewrite: `contact:contact`
    plus `composer require drupal/contact`;
  - a removed module that no release covers is a blocked dependency;
  - a removal with no replacement, such as `migrate_drupal` or a removed library, is a hard break.

  An open hard break or blocked dependency keeps the port `blocked` in `port-summary.sh`.

## What is checked, and what is not

- The test suite runs on Drupal 12.
- The Drupal 11 half of the range is checked statically on a real Drupal 11 core, PHPStan and `php -l`, the way a
  port to Drupal 11 checks Drupal 10 (`verify-core-matrix.sh`). The tests do not run there.
- Code in a `.module` file and `hook_requirements()` still work and go away in Drupal 13. Core says so only when it
  rebuilds the container, so drupilot finds them in the source and reports them as soft deprecations.
- Contrib dependencies decide more than your own code at first: a module whose dependency has no Drupal 12 release
  cannot be installed there. `deps-status.sh` lists them in the assessment.
- `@backupGlobals`, `@backupStaticAttributes`, `@preserveGlobalState`, `@uses` and `@testDox` stay annotations,
  which PHPUnit 12 ignores. Convert them by hand where a test needs them.
- PHPUnit 12 reports a mock that sets no expectation as a notice, and the notice fails the group. Use
  `createStub()`, or `#[AllowMockObjectsWithoutExpectations]`, as a test adaptation.
- A functional test counts one assertion fewer on Drupal 12 than on Drupal 11. Drupal 11's `BrowserTestBase` asserted
  that the test's `$modules` installed (`Enabled modules: ...`); Drupal 12 installs them with the test site and asserts
  nothing. A suite with N functional tests reports N assertions fewer with the same tests, while Unit and Kernel counts
  stay equal. Compare test by test (PHPUnit's `--log-junit` file gives each test's count) before you read a lower total
  as a weakened test. A test that comes from Drupal 9 loses more: each `assertText()` added an assertion, and
  `assertSession()->pageTextContains()`, which checks the same, adds none.

## Updating the site itself

When the site you port on goes from Drupal 11 to 12 (a site test rather than a test-bed), rebuild the caches
(`vendor/bin/dr cache:rebuild`, or `drush cr`) before the database updates. In drupilot's site test, `updatedb` failed
in its requirements check until then: the extension list cached on Drupal 11 still described the custom modules as
they were before the port.
