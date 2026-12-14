# What a port costs

!!! note "Summary"
    When a port ends, drupilot says what it cost in model usage, as an estimate in dollars. It is worked out on your
    machine from the token counts Claude Code already keeps, and nothing is sent anywhere.

## Where you see it

- The final summary of `/drupilot-port`, `/drupilot-refactor`, `/drupilot-test` and a full `/drupilot` run, in one line.
- `port-report.md`, under **Approximate cost**, with a row for each model.
- `port-summary.json`, in `cost`, and the total of a `/drupilot-layers` layer in its report.
- `/drupilot-status`, at any time.

Or ask for it directly, from the Drupal root:

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/analysis/port-cost.sh" --subject web/modules/custom/<module>
```

## It is an estimate, not a bill

The figure is tokens × Anthropic's [API list prices](https://platform.claude.com/docs/en/about-claude/pricing), with
cache reads, cache writes, fast mode and web searches at their own price. With a Claude subscription you are not
charged per token, so read it as the size of the job, not as money you owe. Discounts, taxes and the prices of other
platforms (Amazon Bedrock, Google Cloud) are not in it.

The prices ship with drupilot in `config/pricing.json`, with the date they were checked, which the line shows. A model
that is not there is counted in tokens and marked as having no known price: drupilot never guesses one, and then says
"at least" before the amount.

## What is counted

A Claude Code session can hold several ports and other work. drupilot's scripts log which module each one works on, and
the estimate counts only the requests between one message of yours and the next in which that happened, subagents
included. When one such stretch covers several modules, as `/drupilot-layers` does, each request goes to the module
drupilot worked on next.

So it can be a little off:

- The last answer of the run is not recorded yet when the figure is computed. `/drupilot-status` gives the final one.
- A message in which you and Claude only edited files, without running any of drupilot's scripts, is not counted.
- Something unrelated asked for in the same message as the port is counted.
- Compacting a long conversation, and the small background calls Claude Code makes, are not counted.
- A port made with drupilot 1.1 or earlier has no estimate: nothing logged its sessions.

Claude Code deletes old transcripts, so each port report keeps the totals of its sessions in drupilot's hidden state dir.

## Turning it off

`DRUPILOT_COST_REPORT=off` stops both the log and the estimate. See [Configuration](../reference/configuration.md).
