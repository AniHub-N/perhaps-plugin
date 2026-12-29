# Perhaps

A plain-English map of your project, and a check of every change your AI coding agent makes against it.
Available first for Claude Code. Your own Claude Code does the AI work: no API key.

## Install

You need [Claude Code](https://code.claude.com/docs/en/setup) (run `claude` once to log in) and git.

**macOS / Linux**

```sh
curl -fsSL https://raw.githubusercontent.com/AniHub-N/perhaps-plugin/main/install.sh | sh
```

**Windows** (PowerShell)

```powershell
irm https://raw.githubusercontent.com/AniHub-N/perhaps-plugin/main/install.ps1 | iex
```

Then **fully quit VS Code (or your terminal app) and open it again**, so it sees the new `perhaps`
command. Opening a new terminal tab isn't enough.

Run the same line again to update.

## Use it

Open Claude Code in a git repo and run `/perhaps:map`. The map opens in your browser. After that, every
change Claude Code makes is checked against the map in the background.

## Something wrong?

Run `perhaps doctor`. It checks the install and says what to run to fix each problem.

The **Feedback** button on the map sends your message to the Perhaps developer through
[Formspree](https://formspree.io). It sends only what you type, your email if you add one, the Perhaps
version and which screen you're on. With **Include debug info** ticked, it also sends your OS, CPU and
the last 50 lines of `.perhaps/hook.log`, and shows you that text before you send it.

## Uninstall

```sh
claude plugin uninstall perhaps@perhaps-plugin
```

Then delete the `perhaps` binary: `~/.local/bin/perhaps` on macOS and Linux,
`%LOCALAPPDATA%\Perhaps\bin\perhaps.exe` on Windows.

## License

MIT. The `perhaps` binary bundles third-party open-source libraries; their licenses are listed in
`THIRD_PARTY_NOTICES.md`.
