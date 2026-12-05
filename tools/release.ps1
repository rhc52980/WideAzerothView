<#
.SYNOPSIS
  One-step release: bump the version, rebuild the zip, commit, tag, push and publish on GitHub.
.EXAMPLE
  .\tools\release.ps1 -Version 1.0.1 -Notes "Fixes the banner showing on the character screen."
  Needs: git, the GitHub CLI (gh) signed in, and a clean working tree.
#>
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+(\.\d+)?$')][string]$Version,
    [Parameter(Mandatory)][string]$Notes,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (git status --porcelain) { throw 'The working tree has uncommitted changes. Commit or stash them first.' }
if (git tag --list "v$Version") { throw "Tag v$Version already exists." }

# Version in the addon and the README status line.
$tocPath = 'WideAzerothView\WideAzerothView.toc'
$toc = [IO.File]::ReadAllText((Join-Path $root $tocPath))
[IO.File]::WriteAllText((Join-Path $root $tocPath), ($toc -replace '(## Version:\s*)[\d.]+', "`${1}$Version"))
$rd = [IO.File]::ReadAllText((Join-Path $root 'README.md'))
[IO.File]::WriteAllText((Join-Path $root 'README.md'), ($rd -replace '(early version \()[\d.]+(\))', "`${1}$Version`${2}"))

# Changelog entry (newest first).
$cl = [IO.File]::ReadAllText((Join-Path $root 'CHANGELOG.md'))
[IO.File]::WriteAllText((Join-Path $root 'CHANGELOG.md'), ($cl -replace '(# Changelog\r?\n\r?\n)', "`${1}## $Version`n- $Notes`n`n"))

& (Join-Path $PSScriptRoot 'build.ps1')
$zip = "dist\WideAzeroth-$Version.zip"
if ($DryRun) { 'Dry run: stopping before commit, push and publish. (git checkout . undoes the version edits.)'; return }

git add -A
git commit -m "Version $Version"
git tag "v$Version"
git push
git push origin "v$Version"
gh release create "v$Version" $zip "$zip.sha256" --title "WideAzeroth $Version for WoW Forever" --notes "$Notes`n`nSHA-256: see the .sha256 file. Install steps are in the README."
"Released v$Version."
