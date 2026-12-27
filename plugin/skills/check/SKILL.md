---
name: check
description: Check the current code change against the Perhaps map - what changed, what wasn't asked for, and what else it affects. Use when the user asks what a change did, whether it stayed in scope, or to review a change with Perhaps.
argument-hint: "[what you asked for]"
allowed-tools: mcp__plugin_perhaps_perhaps__perhaps_check, mcp__plugin_perhaps_perhaps__perhaps_task, mcp__plugin_perhaps_perhaps__perhaps_answer, mcp__plugin_perhaps_perhaps__perhaps_open, Read, Grep, Glob
---

# Check a change

The plugin already checks each task in the background when you finish. Use this to check on demand.

1. Call `perhaps_check` with `prompt` set to what the user asked for, in their words: `$ARGUMENTS`, or the
   request behind the current change. Pass `last_commit: true` if the change is already committed.
2. Answer each TASK with `perhaps_answer` until it says DONE. Judge the change by what the diff shows, not by
   what you meant to do, even if you wrote it.
3. Tell the user what it found: first anything outside their ask, then what else is affected. Offer
   `perhaps_open` to see it on the map.

If there's no map yet, run the `map` skill first.
