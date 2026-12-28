#!/bin/sh
# Perhaps installer for macOS and Linux. No Python needed.
#
#   curl -fsSL https://raw.githubusercontent.com/AniHub-N/perhaps-plugin/main/install.sh | sh
#
# Downloads the `perhaps` binary for this machine from the latest GitHub Release, puts it in
# ~/.local/bin (no admin needed), adds that folder to PATH if it's missing, and installs the
# Claude Code plugin. Safe to run again: it updates what's there.
#
# Options (environment variables):
#   PERHAPS_VERSION=0.2.0       install that release instead of the latest
#   PERHAPS_BIN_DIR=/some/dir   install the binary there instead of ~/.local/bin
#   PERHAPS_SKIP_PLUGIN=1       only install the binary
#   PERHAPS_NO_PATH_CHANGE=1    don't touch shell profiles
#   PERHAPS_DOWNLOAD_BASE=URL   download from there (for testing a build before it's released)
set -u

REPO="AniHub-N/perhaps-plugin"
MARKETPLACE="perhaps-plugin"
BIN_DIR="${PERHAPS_BIN_DIR:-$HOME/.local/bin}"
BIN="$BIN_DIR/perhaps"
PATH_MARK="# Added by the Perhaps installer"

say()  { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
# fail "what went wrong" "the command that fixes it"
fail() {
  printf '\nPerhaps was not installed: %s\n' "$1" >&2
  [ -n "${2:-}" ] && printf 'To fix it, run:\n  %s\n' "$2" >&2
  printf 'Then run this installer again.\n' >&2
  exit 1
}
have() { command -v "$1" >/dev/null 2>&1; }

download() { # url file
  if have curl; then curl -fsSL --retry 3 --connect-timeout 20 -o "$2" "$1"
  elif have wget; then wget -q -O "$2" "$1"
  else return 127; fi
}

sha256() {
  if have sha256sum; then sha256sum "$1" | cut -d' ' -f1
  elif have shasum; then shasum -a 256 "$1" | cut -d' ' -f1
  else echo ""; fi
}

# --- 1. which binary --------------------------------------------------------------------------------
step "Checking this machine"
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)  OS=linux ;;
  *) fail "Perhaps runs on macOS, Linux and Windows, and this is $(uname -s)." \
          "uname -s   # on Windows, use install.ps1 in PowerShell instead" ;;
esac
case "$(uname -m)" in
  x86_64|amd64)  CPU=x64 ;;
  arm64|aarch64) CPU=arm64 ;;
  *) fail "Perhaps has no build for this CPU ($(uname -m))." "" ;;
esac
# A Terminal running under Rosetta reports x86_64 on an Apple Silicon Mac: use the native build.
if [ "$OS" = macos ] && [ "$CPU" = x64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then
  CPU=arm64
fi
if [ "$OS" = linux ] && [ "$CPU" = arm64 ]; then
  fail "Perhaps doesn't have a Linux arm64 build yet (only x64)." ""
fi
ASSET="perhaps-$OS-$CPU"
if [ -n "${PERHAPS_VERSION:-}" ]; then
  BASE="https://github.com/$REPO/releases/download/v${PERHAPS_VERSION#v}"
else
  BASE="https://github.com/$REPO/releases/latest/download"
fi
[ -n "${PERHAPS_DOWNLOAD_BASE:-}" ] && BASE="$PERHAPS_DOWNLOAD_BASE"
say "This is $OS on $CPU: installing $ASSET."

have git || say "Note: Perhaps needs git to map a repo, and git isn't installed. Install it before you use Perhaps."

# --- 2. remove an older Python install (the zip / uv one), so two copies don't fight ----------------
# Best-effort: whatever uv says or does, the install carries on.
# >>> remove_old_uv
remove_old_uv() {
  if ! have uv; then say "No uv on this machine, so no older Python install to remove."; return 0; fi
  # A half-removed uv install doesn't appear in the list; uv only warns about it.
  if ! uv tool list 2>&1 | grep -qE '^perhaps |`perhaps`'; then say "No older uv install of Perhaps found."; return 0; fi
  step "Removing the older Python version of Perhaps (uv)"
  if uv tool uninstall perhaps >/dev/null 2>&1; then say "Removed it."
  else say "Couldn't remove the older uv install. Carrying on; to remove it later run: uv tool uninstall perhaps"; fi
  return 0
}
# <<< remove_old_uv
remove_old_uv || true

# --- 3. download --------------------------------------------------------------------------------------
step "Downloading $ASSET"
mkdir -p "$BIN_DIR" || fail "Couldn't create $BIN_DIR." "mkdir -p \"$BIN_DIR\""
TMP="$(mktemp "${TMPDIR:-/tmp}/perhaps.XXXXXX")" || fail "Couldn't create a temporary file." "df -h /tmp"
trap 'rm -f "$TMP" "$TMP.sums"' EXIT
download "$BASE/$ASSET" "$TMP"
case $? in
  0) ;;
  127) fail "Neither curl nor wget is installed, so the download can't run." \
            "sudo apt-get install -y curl   # or: brew install curl" ;;
  *) fail "Couldn't download $BASE/$ASSET (offline, blocked by a proxy, or no release yet)." \
          "curl -fIL $BASE/$ASSET" ;;
esac
if download "$BASE/SHA256SUMS" "$TMP.sums" 2>/dev/null; then
  want="$(grep -E " \*?$ASSET\$" "$TMP.sums" | cut -d' ' -f1)"   # "*name": binary-mode marker
  got="$(sha256 "$TMP")"
  if [ -n "$want" ] && [ -n "$got" ] && [ "$want" != "$got" ]; then
    fail "The download is damaged (its checksum doesn't match the release)." \
         "curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | sh"
  fi
fi
chmod +x "$TMP"
# mv replaces the file in one step, so a running `perhaps` keeps working and re-running updates.
mv -f "$TMP" "$BIN" || fail "Couldn't write $BIN." "ls -ld \"$BIN_DIR\""
trap - EXIT
rm -f "$TMP.sums"

# --- 4. macOS Gatekeeper ------------------------------------------------------------------------------
if [ "$OS" = macos ]; then
  xattr -d com.apple.quarantine "$BIN" 2>/dev/null || true
fi

# --- 5. check it runs ---------------------------------------------------------------------------------
step "Checking the perhaps command"
if ! VERSION_OUT="$("$BIN" --version 2>&1)"; then
  if [ "$OS" = macos ]; then
    say "macOS blocked perhaps from running. Open System Settings > Privacy & Security, click"
    say "\"Allow Anyway\" next to perhaps, then run this installer again."
    exit 1
  fi
  fail "The perhaps binary didn't start: $VERSION_OUT" "\"$BIN\" --version"
fi
say "Installed $VERSION_OUT at $BIN"

# --- 6. PATH -----------------------------------------------------------------------------------------
case ":$PATH:" in
  *":$BIN_DIR:"*) ON_PATH=1 ;;
  *) ON_PATH=0 ;;
esac
if [ "$ON_PATH" = 0 ] && [ "${PERHAPS_NO_PATH_CHANGE:-}" != 1 ]; then
  step "Adding $BIN_DIR to your PATH"
  case "$BIN_DIR" in
    "$HOME"/*) LINE="export PATH=\"\$HOME/${BIN_DIR#"$HOME"/}:\$PATH\"" ;;
    *) LINE="export PATH=\"$BIN_DIR:\$PATH\"" ;;
  esac
  case "$(basename "${SHELL:-sh}")" in
    zsh)  PROFILES="$HOME/.zshrc $HOME/.zprofile" ;;
    bash) PROFILES="$HOME/.bashrc"; [ "$OS" = macos ] && PROFILES="$HOME/.bash_profile $HOME/.bashrc" ;;
    fish) PROFILES="" ;;
    *)    PROFILES="$HOME/.profile" ;;
  esac
  if [ "$(basename "${SHELL:-sh}")" = fish ]; then
    fish -c "fish_add_path -U '$BIN_DIR'" 2>/dev/null || say "Add it yourself:  fish_add_path $BIN_DIR"
  fi
  for f in $PROFILES; do
    if ! grep -qs "$PATH_MARK" "$f"; then
      printf '\n%s\n%s\n' "$PATH_MARK" "$LINE" >> "$f" && say "Added it to $f"
    fi
  done
fi
export PATH="$BIN_DIR:$PATH"

# --- 7. Claude Code plugin ----------------------------------------------------------------------------
if [ "${PERHAPS_SKIP_PLUGIN:-}" = 1 ]; then
  say "Skipped the Claude Code plugin (PERHAPS_SKIP_PLUGIN=1)."
  exit 0
fi
step "Installing the Claude Code plugin"
CLAUDE="$(command -v claude 2>/dev/null || true)"
for c in "$HOME/.local/bin/claude" "$HOME/.claude/local/claude"; do
  [ -z "$CLAUDE" ] && [ -x "$c" ] && CLAUDE="$c"
done
if [ -z "$CLAUDE" ]; then
  fail "The perhaps command is installed, but Claude Code isn't, and Perhaps runs inside it." \
       "curl -fsSL https://claude.ai/install.sh | bash"
fi

MARKETS="$("$CLAUDE" plugin marketplace list --json 2>/dev/null | tr -d '\n')"
# The older zip install added a local marketplace called "perhaps". Remove it so every hook doesn't run
# twice, unless it's a git clone (someone working on Perhaps itself): then only say so.
OLD_PATH="$(printf '%s' "$MARKETS" | sed -n 's/.*"name": *"perhaps", *"source": *"directory", *"path": *"\([^"]*\)".*/\1/p')"
if [ -n "$OLD_PATH" ]; then
  if [ -d "$OLD_PATH/.git" ]; then
    say "Note: perhaps@perhaps from $OLD_PATH is installed too. Keep only one:"
    say "  claude plugin uninstall perhaps@perhaps"
  else
    "$CLAUDE" plugin uninstall perhaps@perhaps >/dev/null 2>&1 || true
    "$CLAUDE" plugin marketplace remove perhaps >/dev/null 2>&1 || true
    say "Removed the older Perhaps plugin (from the zip)."
  fi
fi

if printf '%s' "$MARKETS" | grep -q "\"name\": *\"$MARKETPLACE\""; then
  "$CLAUDE" plugin marketplace update "$MARKETPLACE" >/dev/null 2>&1 \
    || fail "Couldn't update the Perhaps plugin marketplace." "claude plugin marketplace update $MARKETPLACE"
  say "Updated the plugin marketplace."
else
  OUT="$("$CLAUDE" plugin marketplace add "$REPO" 2>&1)" \
    || fail "Couldn't add the Perhaps plugin marketplace: $OUT" "claude plugin marketplace add $REPO"
  say "Added the plugin marketplace."
fi

# `claude plugin install` succeeds without changing anything when the plugin is already there (it only
# mentions a newer version), so an already-installed plugin is updated instead.
# >>> install_plugin
install_plugin() {
  if OUT="$("$CLAUDE" plugin install "perhaps@$MARKETPLACE" 2>&1)"; then
    if ! printf '%s' "$OUT" | grep -qi "already installed"; then say "Installed the plugin."; return 0; fi
    if UOUT="$("$CLAUDE" plugin update "perhaps@$MARKETPLACE" 2>&1)"; then say "Updated the plugin."
    else fail "Couldn't update the Claude Code plugin: $UOUT" "claude plugin update perhaps@$MARKETPLACE"; fi
  elif "$CLAUDE" plugin update "perhaps@$MARKETPLACE" >/dev/null 2>&1; then
    say "Updated the plugin."
  else
    fail "Couldn't install the Claude Code plugin: $OUT" "claude plugin install perhaps@$MARKETPLACE"
  fi
}
# <<< install_plugin
install_plugin

"$BIN" doctor --quiet >/dev/null 2>&1 || say "Some checks didn't pass. Run:  perhaps doctor"

printf '\nDone. Perhaps is installed.\n\n'
say "Now fully quit VS Code (or your terminal app) and open it again, so it sees the new perhaps"
say "command. A new terminal tab isn't enough. Then open Claude Code in a git repo and run:  /perhaps:map"
