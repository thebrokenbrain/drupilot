# drupilot

![drupilot — Code. Fly. Conquer.](assets/drupilot.png)

drupilot is a Claude Code plugin that ports modules and themes from any older
Drupal to Drupal 10, 11 or 12, deterministic tools first: a non-destructive viability assessment,
a minimal port that preserves behaviour (Phase 1), an opt-in "modern Drupal way"
refactor (Phase 2), the module's own test suite run in DDEV as the proof, and
an optional, always-confirmed contribution back to Drupal.org.

It plans each port before it touches code (the upgrade plan), checks every PHP
of the window, and records deterministic findings. Drupal 12 is the default
target; Drupal 11 is one word away, and a module already on it can go to its
newest minor (11.4 to 11.5).

!!! note "This site is being built"
    Most of the user guide still lives in the
    [README](https://github.com/thebrokenbrain/drupilot#readme) while the guide
    pages are written. The install, upgrade and concept pages are here, and the
    reference pages below, except Per-module state (hand-written), are
    generated from the plugin's own sources, so they are always current.

## Getting started

- [Install](getting-started/install.md) — requirements, install, update.
- [Upgrading from 1.0 to 1.1](upgrading/1.0-to-1.1.md) — the new default target, and how to keep the old one.
- [Upgrading from 0.9 to 1.0](upgrading/0.9-to-1.0.md) — what changes for a project drupilot 0.9 set up.

## Concepts

- [Upgrade paths](concepts/upgrade-paths.md) — the source and target majors, the PHP target and the upgrade plan.
- [PHP and the core target](concepts/php-and-core-target.md) — the PHP window and the declared core range.
- [The pipeline](concepts/pipeline.md) and [Determinism and replay](concepts/determinism-and-replay.md).

## Guides

- [Drupal 12](guides/drupal-12.md) — what is different about a port to Drupal 12.
- [Update a whole site](guides/site-update.md) — the order of work and a prompt to take a site from 11.4 to 11.5.

## Reference

- [Commands](reference/commands.md) — every slash command, its arguments and tools.
- [Configuration](reference/configuration.md) — every `DRUPILOT_*` setting, its default and how it resolves.
- [Choices](reference/choices.md) — the tabbed decisions and how to pre-answer them.
- [Scripts](reference/scripts.md) — the usage of every script.
- [Skills and agents](reference/skills-and-agents.md) — what the commands load.
- [Toolchain](reference/toolchain.md) — the verified development toolchain.
- [Drupal deprecations](reference/deprecations.md) — what the deprecation explainer knows.
- [Per-module state](reference/state.md) — the `state.json` record behind `/drupilot-status`.

## Contributing

[How drupilot is developed](contributing/index.md): the checks, the docs and
the architecture decision records.
