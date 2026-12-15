# 0036 — One frozen plan per module

- **Status:** accepted
- **Date:** 2026-12-14
- **Decided by:** the repository owner (the feature) and the 1.3 working session (the form)
- **Amends:** [ADR 0018](0018-freezing-the-upgrade-plan.md), point 2

## Context

The lock is keyed by the Drupal root and held one upgrade plan (ADR 0018). On a
root with several modules, as `/drupilot-layers` and a whole site have:

- planning module B replaced module A's plan. Going back to A resolved it again,
  without the analyzer evidence of its final plan and with whatever the version
  data said by then, which is what deterministic mode is there to prevent;
- a reader that asked the root for "the plan" got the last one, so a command
  could apply B's range to A.

## Decision

1. **The plan frozen last stays where it was**, in `upgrade_plan`,
   `upgrade_plan_hash`, `upgrade_plan_phase` and `data_hash`. When another
   module's plan is frozen, `plan_freeze` first moves those four keys to
   `upgrade_plans[<machine name>]`, in the same write. No module is in both
   places, and `upgrade_plans` is absent while the root has one plan.
2. **The lock keeps its schema number.** A root with one module has the same
   lock as before, byte for byte. An older lock needs no migration. An older
   drupilot reads the last plan, as it always did, and ignores the new key; a
   plan it freezes is the newest of its module, so `upgrade_plan` wins over an
   `upgrade_plans` entry of the same module.
3. **Two kinds of question.** What the modules of a root share (the target major,
   the test-bed's core and PHP) is read with `plan_get PATH ROOT`, from the plan
   frozen last. What belongs to one module (its range, `require.php`, its PHP
   floor, its hops) is read with `plan_get_own SUBJECT PATH`. The prompts only
   use the second.
4. **Staleness does not change.** A module's plan is reused or refused by the
   rules of ADR 0018, against its own frozen plan.

## Consequences

- The rendered configs (`rector.php`, `phpstan.neon`) are still one set per root.
  They are rendered from the plan of the module being worked on, and an untouched
  render is replaced when the module changes.
- The plan of a module that left the root stays in the lock until
  the lock is cleared. It is read for no other module.
- `lock_show` prints the other plans as one line of facts each.
