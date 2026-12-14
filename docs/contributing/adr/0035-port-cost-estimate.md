# 0035 — What a port cost, estimated from Claude Code's own transcripts

- **Status:** accepted
- **Date:** 2026-12-14
- **Decided by:** the working session, on the project owner's request for an approximate cost per port

## Context

The owner asked for the approximate cost of a port when it ends, priced by token. A plugin gets no usage data from
Claude Code: no hook or environment variable carries it. The transcripts on disk do, response by response, with the
model and the split of cached tokens. A session may hold several ports and unrelated work.

## Decision

1. **Read the local transcripts**, only the time, model and token counts of each response, and send nothing anywhere.
   Their format is not a documented interface, so anything unreadable gives `n/a`, never an error and never a guess.
2. **Attribute by turn.** The flow's scripts log the session and subject they work on (`usage_mark`). A turn counts only
   when it has such a mark, and within it a request goes to the subject of the next mark. The whole session would count
   unrelated work; only the time between marks would miss the reading and editing before each script.
3. **Prices are data** (`config/pricing.json`), copied from Anthropic's pricing page with the date. An unknown model is
   counted in tokens without a price.
4. **Always worded as an estimate at API list prices**, since a subscription is not charged per token.
5. **On by default**, with `DRUPILOT_COST_REPORT=off` to stop the log and the figure.

## Evidence

With every turn marked, the estimate equals the cost Claude Code itself recorded in all the lab sessions still on disk
(7 of 7, with and without subagents). The same formula matched 88 of 88 recorded lab runs of drupilot 1.1.

## Consequences

- `port-summary.json` gains `cost` (nullable, the version stays 1).
- The prices need a check when Anthropic changes them or ships a model; `tests/unit/port_cost.sh` holds their shape.
- If Claude Code changes its transcripts, the estimate disappears from the reports and nothing else breaks.
