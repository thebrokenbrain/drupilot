# Upgrade paths

!!! note "Summary"
    Before it changes any code, drupilot resolves an **upgrade plan**: where
    your module comes from, which Drupal it goes to, the core range it will
    declare and the PHP versions it must run on. Every later step reads its
    versions from that plan. The plan is frozen in the project's lock, so a
    port can be repeated with the same versions.

## The three axes

A port is a point on three axes.

- **Source major (S)**: the oldest Drupal whose APIs the code still uses.
  `scripts/analysis/detect-source.sh` reads it from the code: the
  `core_version_requirement`, `.info` files, the APIs it calls (ADR 0016).
- **Target major (T)**: the Drupal you port to: 10, 11 or 12. A request that
  names it ("port this to Drupal 11"), `--target N` or `DRUPILOT_TARGET_MAJOR`
  sets it. Otherwise a guided setup asks, and an unattended run takes 12, or 11
  for a module inside a Drupal 11 site: drupilot never upgrades a site. See
  [the paths](#the-paths).
- **PHP target (P)**: the PHP the code runs on in the test-bed and on your
  site, set by `DRUPILOT_PHP_TARGET` or the setup's PHP tab.

From these the plan derives:
- **the declared range C**: the module's `core_version_requirement`, and its
  floor F, the lowest core minor kept;
- **the PHP floor L**: the lowest PHP that range admits, raised to what the
  code itself needs;
- **the PHP window [L..P]**: every PHP the code must work on.

PHPStan checks the code against that window (`phpVersion`, ADR 0020), and
Rector rewrites nothing past L (ADR 0002).

## The paths

Every source goes to every later target in one port; no path needs a stop in
between.

| From | to Drupal 10 | to Drupal 11 | to Drupal 12 |
| --- | --- | --- | --- |
| Drupal 8 or 9 | yes | yes | yes |
| Drupal 10 | the newest 10.x | yes | yes |
| Drupal 11 | no | the newest 11.x | yes |
| Drupal 12 | no | no | the newest 12.x |
| Drupal 7 | no | a rewrite, experimental | a rewrite, experimental |

What each target means today:

- **Drupal 12** (12.0.0, 2026-12-11) is the newest, and the default. See [Drupal 12](../guides/drupal-12.md).
- **Drupal 11** is supported until December 2028. Any older module goes there
  directly, and one already on it goes to the newest 11.x.
- **Drupal 10** is end of life: it gets no more security releases. Port to it
  only for a site that cannot move further yet.

A site moves one major at a time, but a module does not have to: one release
that declares `^11.4 || ^12` works before and after the site's update.

### Updating inside one major

"Update this module to Drupal 11.5", or `--target 11.5`, takes a module that
already runs on 11.4 to the newest 11.x. The plan has no hop:

- the test-bed runs the newest minor, whichever one you name;
- Rector gets the sets of the older majors, and those of Drupal 11 up to the
  lowest minor the module declares. Every core the module supports has those
  replacements;
- what a later minor deprecated still works on all of Drupal 11. It is listed
  as a soft deprecation (`DRUPILOT_SOFT_DEPRECATIONS`). To fix it now, raise the
  floor: plan with `--range '^11.5'`;
- the declared range does not change.

A module inside a site on an older minor (11.4) is ported in a test-bed when you
name the minor or set `DRUPILOT_WORKSPACE_DIR`. With `--target 11` it stays in the site, and is then only tested
on the site's own version: update the site's core first to test on the newest
(see [Update a whole site](../guides/site-update.md)).

### Pre-releases

A major that has no stable release yet is a pre-release target. It needs an
opt-in (`DRUPILOT_ALLOW_PRERELEASE`): the `ALLOW_PRERELEASE` tab asks it in a
guided run (default: no, the newest supported major), and an unattended run stops on the
refusal. There is none today.

## Hops

The path from S to T is a list of **hops**, one per major: a Drupal 9 module
going to 11 takes the hops `9-10` and `10-11`. Each hop brings its
drupal-rector sets, the per-minor sets of the major it leaves. They are
rendered into `rector.php` (ADR 0019), together with the sets of every major
from Drupal 8 on: code that declares Drupal 10 can still carry a Drupal 8
call (ADR 0034). A
module already on T (S = T) has no hop: see
[Updating inside one major](#updating-inside-one-major).

A Drupal 7 module takes the `d7-assisted` track. It is a rewrite, not an
upgrade: it is experimental, and it never runs in an autonomous run.

## The core range: strategies

The range the port declares follows a **strategy**. The `/drupilot-port`
"Core target" tab answers it, or `DRUPILOT_CORE_TARGET_STRATEGY`.

| Strategy | For Drupal 10 | For Drupal 11 | For Drupal 12 | 0.9 name |
| --- | --- | --- | --- | --- |
| `auto` | `^10` | `^11` | `^11.4 \|\| ^12` | `auto` |
| `keep-previous` | `^9.5 \|\| ^10` | `^10 \|\| ^11` | `^11.4 \|\| ^12` | `keep-d10` |
| `target-only` | `^10` | `^11` | `^12` | `d11-only` |
| `widest` | as `keep-previous` | as `keep-previous` | as `keep-previous` | none |
| `explicit` | the range you give | the range you give | the range you give | none |

- `auto` keeps the previous major while that major is supported and the port
  stays backwards compatible, else it declares the target only. Drupal 10 is
  end of life, so `auto` for Drupal 11 declares `^11`. A module already
  compatible keeps its declaration (`keep-current`). One pinned below the core
  it has to run on (`~11.4.0` on an 11.5 site) is widened to admit it
  (`^11.4`), since it could not be installed there otherwise.
- A kept floor is raised when the code needs it (`^10.N || ^11`), and a higher
  floor the module already declares is never lowered.
- A kept floor is also raised to the floor of what the module depends on in the
  same Drupal root (its `dependencies:` and a custom base theme, outside core):
  a module that needs one whose range starts at 11.5 cannot install on 11.4.
  That module's frozen plan gives its range, else its `info.yml`.
- `explicit` is `--range`, or a `DRUPILOT_DRUPAL_TARGET` that admits two or
  more majors (ADR 0021).

For Drupal 11 drupilot still writes the 0.9 names in its outputs (see
[Deprecations of drupilot](../reference/deprecations-of-drupilot.md)).

## Two phases

The plan is resolved twice. Both runs go through
`scripts/analysis/upgrade-path.sh`.

1. **Draft**, at `/drupilot-setup`. It resolves T, P, the test-bed's core and
   the toolchain from the code and drupilot's version data, before the
   test-bed exists, and freezes them.
2. **Final**, at `/drupilot-port`, after the assessment and the core-target
   answer. It may only add hops or raise F; it never changes T, P or the
   test-bed (ADR 0018). Asking for anything else is refused with
   `final-changes-frozen`, and the setup has to be re-run.

The lock keeps the frozen plan with its hash (`upgrade_plan`,
`upgrade_plan_hash`, `upgrade_plan_phase`). In deterministic mode
(`DRUPILOT_DETERMINISTIC`, on by default) a later run reuses it while the
request is the same. A change of drupilot's version data never moves a
frozen plan.

Each module keeps its own plan. When several modules share one Drupal root,
the plan frozen last is in those keys and the others are in `upgrade_plans`,
by machine name (ADR 0036): porting a second module, or going back to the
first one, never loses or mixes up a range.

## Core removals

A major can remove core modules, themes and libraries the code still uses:
Drupal 11.0 removed `forum` and `book` among others, Drupal 12 removes
`contact`, `claro`, `migrate_drupal` and Backbone. `scripts/analysis/scan-removals.sh`
looks for them in every major the port crosses, (S, T], from the version data
(ADR 0031):
- a dependency on a removed module, written as core's (`drupal:contact` or
  `contact`);
- a dependency on `migrate_drupal` or `migrate_drupal_ui`, or code that uses
  their namespace;
- a `base theme:` that names a removed theme;
- a test whose `$defaultTheme` names a removed theme (`seven`, `classy` and
  `stable` left core in 10.0): the test no longer starts ("Unknown themes");
- a removed library, in a `*.info.yml`, a `*.libraries.yml`, PHP or Twig.

What happens to each:

| Finding | Action | A hard break? |
|---|---|---|
| A removed module whose contrib project has a release that covers the declared range | `rewrite`: depend on `contact:contact` and require `drupal/contact` | no |
| The same, with no release that covers the range | `blocked`: a blocking dependency, never rewritten (H8) | no, a blocking dependency |
| The same, with the release feed not read (offline) | `verify`: check by hand | no |
| A removed module the site's `composer.json` already requires from contrib | `composer-required`: depend on `contact:contact` (a warning while the `info.yml` names it as core's, an info note for its use in code) | no |
| A removed core library a contrib project carries on (`core/js-cookie`) | as a removed module: use `js_cookie/js-cookie`, depend on `js_cookie:js_cookie` and require `drupal/js_cookie`; a site that already runs the extension installs that module too | no |
| A removed base theme | `decision`: pick a new base theme, or require the contrib theme (then `composer-required`, an info note) | yes, until the contrib theme is required |
| A removed theme a test runs on | `test-update`: the test names a theme core still ships, `stark` unless it needs the markup of a theme (a test adaptation, a warning) | no |
| A removed module with no replacement, `migrate_drupal`, a removed library | `hard-break`: the code must change | yes |

The plan lists them as `core_removals` and `hard_breaks`, from an offline scan,
so it never depends on the network. The assessment reads drupal.org's release
feed (cached for a day; in deterministic mode the answer is frozen in the
lock, per project and declared range), counts the hard breaks in its verdict, and lists them in
`viability-report.md`. Each one is a `human` item of the worklist, and an open
blocking one keeps a ported module `blocked` in `port-summary.sh`.

### The major after the target

A port to Drupal 11.5 also says what Drupal 12 will remove. `toolbar`, for
example, still works in 11.5 and is gone from core in 12. Both
`viability-report.md` and `port-report.md` get a "What Drupal 12 will remove"
section, only when the code uses something on that list. `assess.json` has it as
`next_major`. It never counts in the verdict and never blocks the port.

## Refusals

When no plan fits the request, the resolver writes nothing and exits 2. It
prints the violations and the choices that would resolve each. Examples:
- a PHP target the target's newest release does not support;
- a declared range that excludes the test-bed's core;
- a pre-release major that is not opted into;
- a Drupal 7 source in an autonomous run.

The commands show those choices as the tab to re-ask.

## See the plan

`bash "$CLAUDE_PLUGIN_ROOT/scripts/drupilot.sh" plan show` prints the plan of
the module in the current directory: the frozen one when it exists, else a
draft that is not written. Add `--json` for the plan itself, as
`upgrade-path.sh --json` prints it (its schema is
`schemas/upgrade-plan.schema.json`). The commands and skills render this block
when they load.

## Names

The target major names drupilot's outputs. For Drupal 11 they are the 0.9
names:

| Output | Name |
| --- | --- |
| Local patch | `<module>-port-to-drupal-<T>.patch` |
| Issue fork branch | `<issue>-port-to-drupal-<T>` |
| Test-bed of a loose module | `<module>-d<T>` |
| DDEV project type | `drupal<T>` |
