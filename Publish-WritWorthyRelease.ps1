# Packs WritWorthy/ and publishes the matching changelog section.
# Local:  .\Publish-WritWorthyRelease.ps1
#         .\Publish-WritWorthyRelease.ps1 -Tag v7.6.4
# GitHub: push a tag v7.6.4. .github/workflows/release.yml runs this script.
param(
    [string] $Tag,
    [switch] $SkipTag
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $repositoryRoot

function Get-AddonVersion {
    $manifestPath = Join-Path $repositoryRoot "WritWorthy\WritWorthy.txt"
    $manifestText = Get-Content -Path $manifestPath -Raw
    $versionMatch = [regex]::Match($manifestText, "(?m)^## Version:\s*(\d+(?:\.\d+)*)\s*$")
    $addonVersionMatch = [regex]::Match($manifestText, "(?m)^## AddOnVersion:\s*(\d+)\s*$")
    if (-not $versionMatch.Success -or -not $addonVersionMatch.Success) {
        throw "WritWorthy.txt is missing ## Version or ## AddOnVersion."
    }
    # ## Version is 7.6.4. ## AddOnVersion is the packed 070604. They are not the same number.
    return $versionMatch.Groups[1].Value
}

function Get-ChangelogSection {
    param([string] $Version)
    $changelogPath = Join-Path $repositoryRoot "CHANGELOG.md"
    $lines = Get-Content -Path $changelogPath
    # Headers look like: [B]7.6.4 2026-12-02[/B] ~Glande-Pas
    # Older headers can list two versions: [B]7.5.2, 7.5.6 2025-11-21[/B]
    $headerPattern = "^\[B\]" + [regex]::Escape($Version) + "(?:\s|,|\[)"
    $sectionLines = New-Object System.Collections.Generic.List[string]
    $inSection = $false
    foreach ($line in $lines) {
        if ($line -match $headerPattern) {
            $inSection = $true
            continue
        }
        if ($inSection -and $line -match "^\[B\]") {
            break
        }
        if ($inSection) {
            $sectionLines.Add($line)
        }
    }
    $sectionText = ($sectionLines -join "`n").Trim()
    if (-not $sectionText) {
        throw "CHANGELOG.md has no section [B]$Version."
    }
    return $sectionText
}

$addonVersion = Get-AddonVersion
if (-not $Tag) {
    $Tag = "v$addonVersion"
}
$tagVersion = $Tag -replace "^v", ""
if ($tagVersion -ne $addonVersion) {
    throw "Tag $Tag does not match addon version $addonVersion."
}

$releaseNotes = Get-ChangelogSection -Version $addonVersion
$notesPath = Join-Path $repositoryRoot "WritWorthy-$Tag-notes.md"
$zipPath = Join-Path $repositoryRoot "WritWorthy-$Tag.zip"
Set-Content -Path $notesPath -Value $releaseNotes -Encoding utf8
if (Test-Path $zipPath) {
    Remove-Item $zipPath -Force
}
Compress-Archive -Path (Join-Path $repositoryRoot "WritWorthy") -DestinationPath $zipPath

if (-not $SkipTag) {
    $existingTag = git tag --list $Tag
    if (-not $existingTag) {
        git tag $Tag
    }
    git push origin $Tag
}

gh release create $Tag $zipPath --title "Version $addonVersion" --notes-file $notesPath
Remove-Item $notesPath -Force
Write-Output "Published $Tag with $zipPath"
