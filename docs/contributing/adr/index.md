# Architecture decision records

Each record states one decision, why it was taken and what it implies.
[0000](0000-owner-decisions.md) holds the owner's answers to the 1.0 plan's
open questions, and [0033](0033-1.0-is-the-drupal-11-release.md) is an owner
decision that amends it (the scope of 1.0); the 1.0 spikes add 0001–0006 (0005 is AR-39's, in M9); the others
record forks the working session decided on its own, choosing the option that keeps 0.9 behaviour.

| ADR | Decision |
|---|---|
| [0000](0000-owner-decisions.md) | Owner decisions for drupilot 1.0 |
| [0001](0001-toolchain-pins.md) | Toolchain cell 11 pins drupal-rector 1.1.3 with Rector 2.6.1 and PHPStan 2.2.16 |
| [0002](0002-rector-compat-pass.md) | PHP compat rules run in a second, narrow Rector pass |
| [0003](0003-phpcompatibility.md) | PHPCompatibility 10.0.0-alpha2 runs report-only from its own Composer tree |
| [0004](0004-d12-bed.md) | The provisional D12 cell pins Rector 2.6.1 and coder 9, without drush |
| [0006](0006-headless-ask.md) | Hooks keep `ask`: headless `claude -p` denies it in every permission mode |
| [0007](0007-golden-next-to-the-fixture.md) | The lab goldens live next to their fixture, not inside it |
| [0008](0008-live-router-evals-harness.md) | Live router evals deny every tool through a hook |
| [0009](0009-tab-sequence-counts-shown-tabs.md) | The frozen tab sequence counts the tabs a command shows by header |
| [0010](0010-schema-validator.md) | check-jsonschema validates the schemas in CI, with a jq fallback |
| [0011](0011-release-validation-without-strict.md) | release.sh validates the plugin without `--strict` |
| [0012](0012-docs-site-in-m1.md) | The docs site starts with the pages that exist |
| [0013](0013-config-keys-scope.md) | What the config-keys gate scans, and the comment limit |
| [0014](0014-version-data-hard-gates.md) | The schemas mark what a hard gate reads, and the data follows the source |
| [0015](0015-toolchain-cells.md) | How a test-bed finds its toolchain cell, and how a 0.9 lock is read |
| [0016](0016-source-era-fallback.md) | The source era when no code signal decides, and its confidence |
| [0017](0017-upgrade-plan-resolver.md) | What the upgrade-plan resolver decides where AR-04/AR-06 are silent |
| [0018](0018-freezing-the-upgrade-plan.md) | Freezing the upgrade plan in the lock |
| [0019](0019-rector-template-from-the-plan.md) | rector.php is rendered from the upgrade plan |
| [0020](0020-phpstan-neon-from-the-plan.md) | phpstan.neon is rendered from the upgrade plan |
| [0021](0021-drupal-target-and-target-major.md) | DRUPILOT_DRUPAL_TARGET beside the target major |
| [0022](0022-findings-shape.md) | The shape of findings.json |
| [0023](0023-recipe-catalog.md) | The recipe catalog v1 |
| [0024](0024-worklist-and-actions.md) | The worklist and the actions log |
| [0025](0025-assess-rubric-from-findings.md) | The assessment rubric from findings |
| [0026](0026-digests-rules-the-official-pass-applies.md) | Digests rules the official pass already applies |
| [0027](0027-generated-port-manifest.md) | The generated port manifest |
| [0028](0028-pipeline-stage-contract.md) | The pipeline's stage contract |
| [0029](0029-core-polyfills-as-version-data.md) | Core polyfills are version data |
| [0030](0030-rule-audit-and-generated-compat-pass.md) | The rule audit and the generated compat pass |
| [0031](0031-core-removals-scanner.md) | The core-removals scanner and where its results go |
| [0032](0032-tests-pass-as-a-plan-set.md) | The tests pass is a set of the plan, not a sibling config |
| [0033](0033-1.0-is-the-drupal-11-release.md) | 1.0.0 is the Drupal 11 release; the Drupal 12 preview stays experimental |
| [0034](0034-drupal-12-and-10-targets.md) | Drupal 10, 11 and 12 are targets, from any older major |
| [0035](0035-port-cost-estimate.md) | What a port cost, estimated from Claude Code's own transcripts |
| [0036](0036-one-frozen-plan-per-module.md) | One frozen upgrade plan per module of a Drupal root |
| [0037](0037-what-2.0-would-break.md) | What 2.0 would break (accepted, not scheduled) |

A new ADR takes the next free number, gets a line here and a nav line in
`mkdocs.yml` in the same change (the `docs` gate rejects an orphan page).
