# Update a whole site

!!! note "Summary"
    drupilot ports custom modules and themes; it never updates a site's core or its contrib modules. This page gives
    the order of work to take a site from 11.4 to 11.5 with drupilot doing the custom code, and a prompt for it.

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
   plugins. It keeps what the site had first, and takes out exactly what it added:

    ```bash
    bash "$CLAUDE_PLUGIN_ROOT/scripts/env/remove-toolchain.sh" --dir . --dry-run   # the plan
    bash "$CLAUDE_PLUGIN_ROOT/scripts/env/remove-toolchain.sh" --dir . --yes
    ```

    A package the site already required keeps its constraint, and what it needs stays installed: `drupal/core-dev`
    needs coder and PHPStan, so they leave `require-dev` but not `vendor/`. The rendered `rector.php`, `rector-compat.php`,
    `phpstan.neon` and `phpcs.xml.dist` at the root and the `.drupilot/` reports are not in Composer: delete them when
    you no longer need them.

## A prompt

```text
Update this Drupal 11.4 site to the latest 11.5.x: core, contrib, and the custom modules and themes. Work only in this
local DDEV copy. Do not push.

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
