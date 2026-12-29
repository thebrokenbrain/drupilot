# Update a whole site

!!! note "Summary"
    drupilot ports custom modules and themes; it never updates a site's core or its contrib modules. This page gives
    the order of work to take a site from 11.4 to 11.5, or from Drupal 11 to 12, with drupilot doing the custom code,
    and a prompt for each.

## The order

1. **Before touching Composer**, on the old core: a clean git tree, a database snapshot, and the starting point of each
   custom module's tests. This matters, because a baseline taken after the update calls what the update broke
   "already failing":

    ```bash
    bash "$CLAUDE_PLUGIN_ROOT/scripts/tests/run-phpunit.sh" --subject web/modules/custom/<module> --type all --baseline
    ```

    The port keeps that baseline while the module's code has not changed, and reports a test that passed there and
    fails on the new core as a regression.

2. **Core and contrib**, with Composer and Drush, in their own commit. A custom extension that pins its core
   (`~11.4.0`) does not stop Composer, but Drupal refuses to install or keep it: uninstall it for the update or widen
   its range first.
3. **Custom modules**, dependencies first: `/drupilot:drupilot-layers web/modules/custom run`.
4. **Custom themes**, base themes first: `/drupilot:drupilot web/themes/custom/<theme>`. Rebuild the caches after a
   Twig change before comparing pages (`drush cache:rebuild`).
5. **The site**: tests, watchdog, `drush core:requirements`, and the pages that use the custom code.
6. **drupilot's toolchain out again.** To port on your own site, drupilot adds its dev toolchain to the site's
   `composer.json` (drupal-rector, Rector, PHPStan and its extensions, coder, `drupal/core-dev`) and allows its Composer
   plugins. It keeps what the site had first, and takes out exactly what it added; `--configs` also deletes the root
   configs it rendered (`rector.php`, `rector-compat.php`, `phpstan.neon`, `phpcs.xml.dist`, `.phpstan-cache/`) while
   they are untouched and untracked:

    ```bash
    bash "$CLAUDE_PLUGIN_ROOT/scripts/env/remove-toolchain.sh" --dir . --configs --dry-run   # the plan
    bash "$CLAUDE_PLUGIN_ROOT/scripts/env/remove-toolchain.sh" --dir . --configs --yes
    ```

    A package the site already required keeps its constraint, and what it needs stays installed: `drupal/core-dev`
    needs coder and PHPStan, so they leave `require-dev` but not `vendor/`. What is left is DDEV's and drupilot's own:
    the ddev-drupal-contrib add-on (`ddev add-on remove ddev-drupal-contrib`), `.ddev/config.testing.yaml`, the
    `.drupilot/` reports and `.drupilot.json`. Delete them when you no longer need them.

## A prompt

```text
Update this Drupal 11.4 site to the latest 11.5.x: core, contrib, and the custom modules and themes. Work only in this
local DDEV copy. Do not push.
Run drupilot's scripts from the directory of its enabled version (`claude plugin list`), not from an older copy on disk.

Update core and contrib yourself with Composer and Drush, and port every custom module and theme with the drupilot
plugin. Do not port custom code by hand: if drupilot fails or stops on one, stop and tell me.

1. Preparation, on 11.4: check that git is clean, create a branch, take a database snapshot, and record each custom
   module's tests with drupilot's run-phpunit.sh --baseline. Note the applied patches, config status and watchdog errors.
2. Core and contrib: show me what blocks 11.5 (pinned versions, patches that no longer apply, extensions that do not
   admit it) and wait for my answer. No contrib major upgrades without asking. Keep a patch until you have checked that
   the new version includes it. Run the updates, export the configuration, and commit.
3. Custom code, with the site on 11.5: target Drupal 11. Modules with /drupilot:drupilot-layers web/modules/custom run,
   then each theme with /drupilot:drupilot, base themes first, its Twig overrides included. Only the minimal port. Raise
   a module's lowest core only when its code needs it, and tell me which ones.
4. Verification: repeat the tests and compare them with step 1. Do not relax or skip a test. Check watchdog, the status
   report, the front page, login, content editing and the pages that use the custom code.

One commit per step. At the end, list what changed, what is pending, and the steps to deploy it.
```

The layered port asks before each layer, and each module takes several minutes and a large share of a session's usage.
On a site with many modules, run it one layer at a time: the modules already ported are skipped when you resume.

## From Drupal 11 to 12

The order is the same. What changes on the way:

- **The baseline on Drupal 11.** Take it before Composer touches core. A baseline taken on Drupal 12 shows what the
  update broke as fixed by the port, and the port report says so.
- **Core modules and themes that moved to contrib.** Drupal 12 removes contact, toolbar, search, history, shortcut,
  text_with_summary and the claro, olivero and stable9 themes, among others. Require each contrib project the site uses
  in the same `composer require` as `drupal/core-recommended:^12`, so the configuration and the content stay.
- **PHP 8.5** for the DDEV project, and a Drush that installs on Drupal 12 (core ships `vendor/bin/dr`; see
  [Drupal 12](drupal-12.md)).
- **A cache rebuild before `updatedb`.** Until then the extension list cached on Drupal 11 is the one in use.
- **Security advisories.** Composer 2.9 and later refuses a version that has one. When `drupal/core-recommended` pins
  such a version (in December 2026 every supported Drupal 11 and 12 release pinned `masterminds/html5` 2.12), require
  `drupal/core` instead: Composer then takes the fixed release. drupilot turns that check off only on the test-beds it
  builds, never on your site.
- **Contrib modules with no Drupal 12 release.** Choose the safest way out (a dev release you check, an issue's patch,
  or the lenient plugin on a copy) and keep your own patches.

### From Drupal 10 to 12

Core has no direct update: Drupal 12 removed the database updates older than 11.3 and refuses a Drupal 10 database. Go to the
newest Drupal 11 first, run the database updates there, then go to 12. What helped in drupilot's site test:

- **Port the custom code once**, with target 12 and a range that keeps Drupal 11 (`^11.4 || ^12`), while the site is on
  11: the same code then runs on both sides of the second hop.
- **Contrib modules and themes nobody maintains.** One with no release for 12, and no patch in its issue queue, can be
  moved from `contrib/` to `custom/` and ported like your own code. Take it out of `composer.json`, keep its machine
  name, rebuild the caches, and restart PHP (`ddev restart`): the class map cached in APCu still has the old path.
- **Core's test classes.** The packaged Drupal 12 core comes without `core/tests`, so no kernel or functional test can
  run. Install that one package from source while you port:
  `composer config preferred-install.drupal/core source`, then `composer reinstall drupal/core --prefer-source`. Take
  the setting out again before you deploy (`composer config --unset preferred-install.drupal/core`).
- **`robots.txt`.** Core's scaffold rewrites it, and Drupal 12's no longer has the rules for `/search/`. A site that
  keeps the search module adds them back, with `append` in `composer.json`'s `drupal-scaffold` `file-mapping`.
- **Cron.** Run it with Drush or from the web. In the site test core's own `vendor/bin/dr cron` stopped the search index
  on Drupal 12.0.1 at a node with a file attached.

### A prompt for Drupal 12

```text
Update this Drupal 11 site to Drupal 12: core, contrib, and the custom modules and themes. Work only in this local
DDEV copy. Do not push or touch production.
Run drupilot's scripts from the directory of its enabled version (`claude plugin list`), not from an older copy on disk.

Update core and contrib yourself with Composer and Drush, and port every custom module and theme with the drupilot
plugin (/drupilot:drupilot-layers web/modules/custom run, sharing this site, then each theme, base themes first). Do not
port custom code by hand: if drupilot fails or stops on one, tell me.

- Only the minimal port, no refactoring.
- Before anything, create a branch, take a ddev snapshot, and record the starting point: versions, patches, and each
  custom module's tests with drupilot's run-phpunit.sh --baseline, on Drupal 11.
- Lose no content or configuration. Keep the site's own patches.
- Do not relax or disable any test.
- If a contrib module has no Drupal 12 release, choose the safest way out, apply it and explain it to me.

At the end, check the tests, the front page, contact, search, login and content editing, take drupilot's toolchain out
with scripts/env/remove-toolchain.sh --configs, and sum up what changed, what is pending, and anything odd drupilot did.
```
