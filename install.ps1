# Perhaps installer for Windows. No Python needed, no admin needed.
#
#   irm https://raw.githubusercontent.com/AniHub-N/perhaps-plugin/main/install.ps1 | iex
#
# Downloads perhaps.exe from the latest GitHub Release into %LOCALAPPDATA%\Perhaps\bin, adds that
# folder to your user PATH if it's missing, and installs the Claude Code plugin. Safe to run again:
# it updates what's there, even while Perhaps is running.
#
# Options (set before running):
#   $env:PERHAPS_VERSION = "0.2.0"       install that release instead of the latest
#   $env:PERHAPS_BIN_DIR = "D:\tools"    install perhaps.exe there instead
#   $env:PERHAPS_SKIP_PLUGIN = "1"       only install perhaps.exe
#   $env:PERHAPS_NO_PATH_CHANGE = "1"    don't change your user PATH
#   $env:PERHAPS_DOWNLOAD_BASE = "URL"   download from there (for testing a build before it's released)

# >>> helpers
# Windows PowerShell 5.1 turns anything a program writes to stderr into a fatal error while
# $ErrorActionPreference is "Stop", even with 2>$null. These run a program with that switched off,
# return its output as plain text, and leave its exit code in $LASTEXITCODE.
function Invoke-Quiet {
    $cmd = $args[0]
    $rest = @($args | Select-Object -Skip 1)   # always an array: a lone string would be splatted letter by letter
    $old = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    try { $out = @(& $cmd @rest 2>&1 | ForEach-Object { "$_" }) }
    catch { $out = @("$_"); $global:LASTEXITCODE = 1 }
    finally { $ErrorActionPreference = $old }
    return $out
}
function Invoke-StdOut {   # stdout only, for JSON
    $cmd = $args[0]
    $rest = @($args | Select-Object -Skip 1)   # always an array: a lone string would be splatted letter by letter
    $old = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    try { $out = @(& $cmd @rest 2>$null | ForEach-Object { "$_" }) }
    catch { $out = @(); $global:LASTEXITCODE = 1 }
    finally { $ErrorActionPreference = $old }
    return $out
}

# Claude Code's marketplaces, one object each. Windows PowerShell 5.1's ConvertFrom-Json returns a
# JSON array as a single object, so it's unrolled here; nothing on failure.
function Get-Marketplaces($claude) {
    try {
        $json = (Invoke-StdOut $claude plugin marketplace list --json) -join "`n"
        if (-not $json.Trim()) { return @() }
        return @($json | ConvertFrom-Json | ForEach-Object { $_ })
    } catch { return @() }
}

# An older Python install (the zip / uv one) would fight the new binary. Removing it is best-effort:
# whatever uv says or does, the install carries on.
function Remove-OldUvInstall {
    try {
        if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
            Write-Host "No uv on this machine, so no older Python install to remove."; return
        }
        # A half-removed uv install doesn't appear in the list; uv only warns about it.
        $list = (Invoke-Quiet uv tool list) -join "`n"
        if ($list -notmatch '(?m)^perhaps |`perhaps`') { Write-Host "No older uv install of Perhaps found."; return }
        Write-Host "`n==> Removing the older Python version of Perhaps (uv)"
        $out = (Invoke-Quiet uv tool uninstall perhaps) -join " "
        if ($LASTEXITCODE -eq 0) { Write-Host "Removed it." }
        else { Write-Host "Couldn't remove the older uv install ($out). Carrying on; to remove it later, close VS Code and run:  uv tool uninstall perhaps" }
    } catch {
        Write-Host "Skipped removing an older uv install ($_). Carrying on."
    }
}
# `claude plugin install` succeeds without changing anything when the plugin is already there (it only
# mentions a newer version), so an already-installed plugin is updated instead. Fail is the
# installer's own (it stops the install with the fix).
function Install-Plugin($claude, $market) {
    $out = (Invoke-Quiet $claude plugin install "perhaps@$market") -join " "
    if ($LASTEXITCODE -eq 0 -and $out -notmatch "already installed") { return "Installed the plugin." }
    $uout = (Invoke-Quiet $claude plugin update "perhaps@$market") -join " "
    if ($LASTEXITCODE -ne 0) {
        if ($out -match "already installed") { Fail "Couldn't update the Claude Code plugin: $uout" "claude plugin update perhaps@$market" }
        Fail "Couldn't install the Claude Code plugin: $out" "claude plugin install perhaps@$market"
    }
    return "Updated the plugin."
}
# <<< helpers

# Everything is inside a function so a failure returns instead of closing the window (`irm | iex`
# runs in your own PowerShell session).
function Install-Perhaps {
    $ErrorActionPreference = "Stop"
    $ProgressPreference = "SilentlyContinue"   # Invoke-WebRequest is many times slower with the progress bar
    $repo = "AniHub-N/perhaps-plugin"
    $market = "perhaps-plugin"
    $binDir = if ($env:PERHAPS_BIN_DIR) { $env:PERHAPS_BIN_DIR } else { Join-Path $env:LOCALAPPDATA "Perhaps\bin" }
    $exe = Join-Path $binDir "perhaps.exe"

    function Step($text) { Write-Host "`n==> $text" }
    function Fail($what, $fix) {
        Write-Host "`nPerhaps was not installed: $what" -ForegroundColor Red
        if ($fix) { Write-Host "To fix it, run:`n  $fix" }
        Write-Host "Then run this installer again."
        throw "PERHAPS_INSTALL_FAILED"
    }

    # --- 1. which binary --------------------------------------------------------------------------
    Step "Checking this machine"
    $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    switch ($arch) {
        "AMD64" { $cpu = "x64" }
        "ARM64" { $cpu = "x64"; Write-Host "Windows on Arm: using the x64 build (Windows runs it through emulation)." }
        default { Fail "Perhaps has no build for this CPU ($arch)." "" }
    }
    $asset = "perhaps-windows-$cpu.exe"
    $base = if ($env:PERHAPS_VERSION) { "https://github.com/$repo/releases/download/v$($env:PERHAPS_VERSION.TrimStart('v'))" }
            else { "https://github.com/$repo/releases/latest/download" }
    if ($env:PERHAPS_DOWNLOAD_BASE) { $base = $env:PERHAPS_DOWNLOAD_BASE.TrimEnd("/") }
    Write-Host "This is Windows on $cpu`: installing $asset."
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Host "Note: Perhaps needs git to map a repo, and git isn't installed. Install it first:  winget install Git.Git"
    }
    # Windows PowerShell 5.1 may default to TLS 1.0, which GitHub refuses.
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

    # --- 2. remove an older Python install (the zip / uv one), so two copies don't fight ----------
    Remove-OldUvInstall

    # --- 3. download ------------------------------------------------------------------------------
    Step "Downloading $asset"
    try { New-Item -ItemType Directory -Force -Path $binDir | Out-Null }
    catch { Fail "Couldn't create $binDir." "New-Item -ItemType Directory -Force -Path `"$binDir`"" }
    $tmp = Join-Path $binDir "perhaps.download"
    try { Invoke-WebRequest -UseBasicParsing -Uri "$base/$asset" -OutFile $tmp }
    catch { Fail "Couldn't download $base/$asset (offline, blocked by a proxy, or no release yet): $($_.Exception.Message)" "Invoke-WebRequest -UseBasicParsing -Method Head $base/$asset" }
    try {
        $sums = (Invoke-WebRequest -UseBasicParsing -Uri "$base/SHA256SUMS").Content
        if ($sums -is [byte[]]) { $sums = [Text.Encoding]::UTF8.GetString($sums) }
        $line = ($sums -split "`n") | Where-Object { $_ -match " \*?$([regex]::Escape($asset))\s*$" } | Select-Object -First 1
        if ($line) {
            $want = ($line -split "\s+")[0].ToLower()
            $got = (Get-FileHash -Algorithm SHA256 $tmp).Hash.ToLower()
            if ($want -ne $got) {
                Remove-Item -Force $tmp
                Fail "The download is damaged (its checksum doesn't match the release)." "irm https://raw.githubusercontent.com/$repo/main/install.ps1 | iex"
            }
        }
    } catch [System.Net.WebException] { }   # no checksum file: carry on
    Unblock-File -Path $tmp -ErrorAction SilentlyContinue

    # A running perhaps.exe can't be overwritten, but it can be renamed: move it aside, then put the
    # new one in place. Old copies are deleted the next time, once nothing uses them.
    Get-ChildItem -Path $binDir -Filter "perhaps.old-*.exe" -ErrorAction SilentlyContinue |
        ForEach-Object { Remove-Item -Force $_.FullName -ErrorAction SilentlyContinue }
    if (Test-Path $exe) {
        try { Rename-Item -Path $exe -NewName "perhaps.old-$([DateTime]::Now.Ticks).exe" }
        catch { Fail "Couldn't replace the old perhaps.exe: $($_.Exception.Message)" "Get-Process perhaps | Stop-Process" }
    }
    Move-Item -Force -Path $tmp -Destination $exe

    # --- 4. check it runs -------------------------------------------------------------------------
    Step "Checking the perhaps command"
    $version = (Invoke-Quiet $exe --version) -join " "
    if ($LASTEXITCODE -ne 0) {
        Fail "perhaps.exe didn't start: $version. Your antivirus may have blocked it; allow $exe and try again." "& `"$exe`" --version"
    }
    Write-Host "Installed $version at $exe"

    # --- 5. PATH ----------------------------------------------------------------------------------
    # First in the user PATH, so an older perhaps (a uv copy that couldn't be removed, say) never wins.
    if ($env:PERHAPS_NO_PATH_CHANGE -ne "1") {
        $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
        $parts = @($userPath -split ";" | Where-Object { $_ })
        $ours = { $_.TrimEnd("\") -ieq $binDir.TrimEnd("\") }
        $wasThere = @($parts | Where-Object $ours).Count -gt 0
        $newPath = (@($binDir) + @($parts | Where-Object { -not (& $ours) })) -join ";"
        if ($newPath -ne $userPath) {
            Step "Putting $binDir first in your PATH"
            [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
            if ($wasThere) { Write-Host "Moved it to the front of your user PATH." } else { Write-Host "Added it to your user PATH." }
        }
    }
    $env:Path = (@($binDir) + @(($env:Path -split ";") | Where-Object { $_ -and $_.TrimEnd("\") -ine $binDir.TrimEnd("\") })) -join ";"

    # A new terminal searches the system PATH before the user's: say so if another perhaps is there.
    $machine = @([Environment]::GetEnvironmentVariable("Path", "Machine") -split ";" | Where-Object { $_ })
    $other = $machine | ForEach-Object { Join-Path $_ "perhaps.exe" } | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($other) { Write-Host "Note: another perhaps in the system PATH runs first: $other. Remove it (it needs admin)." }

    # --- 6. Claude Code plugin --------------------------------------------------------------------
    if ($env:PERHAPS_SKIP_PLUGIN -eq "1") { Write-Host "Skipped the Claude Code plugin (PERHAPS_SKIP_PLUGIN=1)."; return }
    Step "Installing the Claude Code plugin"
    $claude = (Get-Command claude -ErrorAction SilentlyContinue).Source
    if (-not $claude) {
        $local = Join-Path $env:USERPROFILE ".local\bin\claude.exe"
        if (Test-Path $local) { $claude = $local }
    }
    if (-not $claude) {
        Fail "perhaps.exe is installed, but Claude Code isn't, and Perhaps runs inside it." "irm https://claude.ai/install.ps1 | iex"
    }

    $markets = Get-Marketplaces $claude
    # The older zip install added a local marketplace called "perhaps". Remove it so every hook doesn't
    # run twice, unless it's a git clone (someone working on Perhaps itself): then only say so.
    $old = $markets | Where-Object { $_.name -eq "perhaps" -and $_.source -eq "directory" } | Select-Object -First 1
    if ($old) {
        if ($old.path -and (Test-Path (Join-Path $old.path ".git"))) {
            Write-Host "Note: perhaps@perhaps from $($old.path) is installed too. Keep only one:"
            Write-Host "  claude plugin uninstall perhaps@perhaps"
        } else {
            Invoke-Quiet $claude plugin uninstall perhaps@perhaps | Out-Null
            Invoke-Quiet $claude plugin marketplace remove perhaps | Out-Null
            Write-Host "Removed the older Perhaps plugin (from the zip)."
        }
    }

    if ($markets | Where-Object { $_.name -eq $market }) {
        Invoke-Quiet $claude plugin marketplace update $market | Out-Null
        if ($LASTEXITCODE -ne 0) { Fail "Couldn't update the Perhaps plugin marketplace." "claude plugin marketplace update $market" }
        Write-Host "Updated the plugin marketplace."
    } else {
        $out = (Invoke-Quiet $claude plugin marketplace add $repo) -join " "
        if ($LASTEXITCODE -ne 0) { Fail "Couldn't add the Perhaps plugin marketplace: $out" "claude plugin marketplace add $repo" }
        Write-Host "Added the plugin marketplace."
    }

    Write-Host (Install-Plugin $claude $market)

    Invoke-Quiet $exe doctor --quiet | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "Some checks didn't pass. Run:  perhaps doctor" }

    Write-Host "`nDone. Perhaps is installed.`n" -ForegroundColor Green
    Write-Host "Now fully quit VS Code (File > Exit, or close every window) and open it again, so it sees"
    Write-Host "the new perhaps command. A new terminal tab isn't enough. Then open Claude Code in a git"
    Write-Host "repo and run:  /perhaps:map"
}

try { Install-Perhaps }
catch { if ($_.Exception.Message -ne "PERHAPS_INSTALL_FAILED") { Write-Host "`nPerhaps was not installed: $($_.Exception.Message)" -ForegroundColor Red } }
