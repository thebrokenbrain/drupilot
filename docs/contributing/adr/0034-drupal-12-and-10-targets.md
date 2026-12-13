# 0034 — Drupal 10, 11 and 12 are targets, from any older major

- **Status:** accepted
- **Date:** 2026-12-13
- **Decided by:** the project owner asked for Drupal 12 and for every combination of source and target; the points
  below are how the working session did it. The owner then settled points 3, 5 and 8 the same day.

## Context

Drupal 12.0.0 came out on 2026-12-11, a day after 11.5.0. drupilot 1.0 ported to Drupal 11, with Drupal 12 as an
opt-in preview, and nothing to Drupal 10. Several facts changed with the two releases:

- Drupal 10 is end of life: 10.6 gets no more security fixes. Drupal 11.3 does not either; 11.4 does until April
  2027.
- Drupal 11.5 and 12.0 need versions of phpstan-drupal, PHPStan and drupal-rector that 1.0's cells do not pin.
- drupal-rector 1.3.1 ships the sets of Drupal 8 to 12.

## Decision

1. **T is 10, 11 or 12.** `config/targets/12.json` is `supported`, so it needs no opt-in. `config/targets/10.json`
   is `eol`: it resolves, and the commands say that it gets no security fixes. The pre-release mechanism
   (`DRUPILOT_ALLOW_PRERELEASE`, ADR 0017) stays for the next major.
2. **S is any older major from Drupal 8 on.** A plan takes the drupal-rector sets of every family from Drupal 8's to
   that of T − 1, not only those of its hops: code that declares Drupal 10 can still carry a Drupal 8 call. This
   supersedes the point of ADR 0019 that left the Drupal 8 and 9 sets out until their hops were proven. Their names
   are in `config/paths/graph.json` (`set_families`), since those majors have no data file. A Drupal 7 module keeps
   the `d7-assisted` track to 11 and 12; 7 to 10 is refused with the target as the choice.
3. **The default is 12** (owner's decision; it replaces OD-10's "11 for all of 1.0.x"). `default_target_major` has two
   exceptions: a root that already runs a supported older major keeps it, since drupilot never upgrades a site and a
   test-bed of an earlier drupilot must keep its target, and a major without a stable release is never the default. A
   guided setup asks; in a Drupal 11 site it recommends 12 when the module already admits Drupal 11
   (`suggest_target_major`).
4. **The other major of the range is T − 1**, wherever 1.0 meant "Drupal 10": the strategy, the core matrix, the
   hard/soft split of deprecations, the metadata checks, the reports and the issue texts. The JSON keys
   `d10_support`, `d10_floor` and `d10_checked` keep their names (the 0.9 contract) and are about T − 1; the matrix
   adds `prev_major`. Drupal 11 keeps the 0.9 strategy names (CC-07).
5. **A previous major that is end of life is dropped by `auto`**: a port to Drupal 11 now recommends `^11`, as OD-03
   provided for, and one to Drupal 10 recommends `^10`. `keep-previous` still keeps it. A port to Drupal 12
   recommends `^11.4 || ^12`: the owner replaced OD-09's `^11.3`, because 11.3 lost its security support with the
   release of 11.5. A declared higher floor is never lowered.
6. **A toolchain cell can belong to a core minor** (`minors["11.5"].toolchain_cell`), an extension of ADR 0015. The
   cells are `10`, `11` (up to 11.4), `11.5` and `12`, each installed and smoke-tested as one set in a lab bed.
   Cell `10` lists its test packages one by one: the `drupal/core-dev` of Drupal 10 pins an older coder and PHPStan.
7. **Drupal 12's change in hook discovery is a port-safety check** (`hook-not-collected`), an error: the hook stops
   running with no message, so no analyzer and few tests notice.
8. **S = T is an update to the newest minor** (owner's decision: Drupal 11 is current, so 11.4 to 11.5 is a port).
   It has no hop. Rector gets the families older than T and T's own sets up to the floor's minor, because a later
   set's replacement does not exist on every declared core; what those would change is a soft deprecation.
   `--target 11.5` names the minor: the major stays the target, the minor must be released, and
   `resolve-workspace.sh` then refuses a site on an older one. `DRUPILOT_TARGET_MAJOR` stays an integer.

## Consequences

- A port to Drupal 11 with no strategy set now declares `^11`, not `^10 || ^11`. A module that must keep Drupal 10
  answers *Keep* in the Core target tab or sets `DRUPILOT_CORE_TARGET_STRATEGY=keep-d10`. A frozen plan does not
  change.
- A run with no target set, on a loose module, now goes to Drupal 12 and its names follow (`-d12`,
  `port-to-drupal-12`). `DRUPILOT_TARGET_MAJOR=11` gives the 1.0 behaviour.
- A Drupal 12 bed has no drush and no Upgrade Status, until a stable drush release installs there (ADR 0004).
- Superseded: the preview status of Drupal 12 in ADR 0004 and ADR 0033, and the point of ADR 0019 named above.
