---
name: map
description: Map this repo with Perhaps - its main parts, how they connect, its main flows, and a short brief - and open the map in the browser. Use when the user asks to map a project, see how a codebase fits together, or open or refresh the Perhaps map.
argument-hint: "[path] [--force]"
allowed-tools: mcp__plugin_perhaps_perhaps__perhaps_map, mcp__plugin_perhaps_perhaps__perhaps_task, mcp__plugin_perhaps_perhaps__perhaps_answer, mcp__plugin_perhaps_perhaps__perhaps_open, Read, Grep, Glob
---

# Map a repo

Arguments: `$ARGUMENTS` may hold a folder and `--force` (map again from scratch).

Perhaps reads the code's structure and checks your answers against it. You write the descriptions.

1. Call `perhaps_map` (with `path` if a folder was given, `force: true` for `--force`). If it says a map
   exists, skip to step 4.
2. It returns a TASK. Read every page of its input (`perhaps_task` for pages after the first). When the
   input isn't enough to describe a part correctly, open the files yourself.
3. Answer with `perhaps_answer`: a JSON object that follows the task's schema and instructions exactly.
   Use only files, functions and ids that appear in the input. Repeat for each new TASK until it says DONE.
   If a task asks for a correction, fix what it names and send the whole answer again.
4. Call `perhaps_open` and give the user the address, with a two- or three-sentence summary of the map:
   what the project is, its main parts, and anything it lists as not sure or not read.

If `.perhaps/` isn't in `.gitignore`, ask the user whether to share the map with their team (`perhaps share`:
git then sees only map.json, flows.json and layout.json) or keep `.perhaps/` out of git (add it to
`.gitignore`). Don't change either without asking.

Never open `.env` files (`.env`, `.env.local`, `.env.production`...): they hold secrets. `.env.example`
and `.env.sample` are fine. To keep Claude Code out of them for good, suggest `perhaps hook --protect-env`.

If the perhaps tools are missing, Claude Code couldn't start the `perhaps` command. Tell the user to fully
quit and reopen VS Code (or their terminal app) if they installed Perhaps since opening it, and otherwise to
run `perhaps doctor` in a terminal, which says what's wrong and the command that fixes it. If `perhaps`
isn't found at all, they should run the installer again (the one line in the Perhaps README).
