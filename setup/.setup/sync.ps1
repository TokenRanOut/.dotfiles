#requires -Version 7.2
param([switch]$CheckOnly)

$ErrorActionPreference = 'Stop'
if (-not $env:USERPROFILE) { throw 'USERPROFILE is required.' }

$repo = Split-Path (Split-Path $PSScriptRoot)
$mapping = Get-Content -Raw -LiteralPath "$PSScriptRoot/windows.json" | ConvertFrom-Json -AsHashtable
$conflicts = [System.Collections.Generic.List[string]]::new()
$directories = [System.Collections.Generic.List[string]]::new()
$links = @{}
$probeDirectories = [System.Collections.Generic.HashSet[string]]::new()

function Get-ExistingItem($path) {
    try { Get-Item -LiteralPath $path -Force }
    catch [System.Management.Automation.ItemNotFoundException] { return $null }
}

function Plan-SkillDirectory($source, $destination, $nearest) {
    $existing = Get-ExistingItem $destination
    if ($existing -and (!$existing.PSIsContainer -or $existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        $conflicts.Add($destination)
        return
    }
    if ($existing) {
        $nearest = $destination
    } else {
        $directories.Add($destination)
        [void]$probeDirectories.Add($nearest)
    }

    foreach ($item in Get-ChildItem -LiteralPath $source -Force) {
        if ($item.Name -eq '.DS_Store') { continue }
        $path = Join-Path $destination $item.Name
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Unexpected source link: $($item.FullName)"
        }
        if ($item.PSIsContainer) {
            Plan-SkillDirectory $item.FullName $path $nearest
            continue
        }
        $file = Get-ExistingItem $path
        if (!$file) {
            $links[$path] = $item.FullName
            [void]$probeDirectories.Add($nearest)
        } elseif ($file.PSIsContainer -or $file.LinkType -ne 'SymbolicLink' -or $file.ResolveLinkTarget($false).FullName -ne $item.FullName) {
            $conflicts.Add($path)
        }
    }
}

foreach ($entry in $mapping.GetEnumerator()) {
    $source = Join-Path $repo $entry.Key
    $destination = [Environment]::ExpandEnvironmentVariables($entry.Value)
    $parent = Get-ExistingItem (Split-Path $destination)
    if ($parent -and (!$parent.PSIsContainer -or $parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        $conflicts.Add($parent.FullName)
        continue
    }
    $nearest = if ($parent) { $parent.FullName } else { $env:USERPROFILE }
    Plan-SkillDirectory $source $destination $nearest
}
if ($conflicts.Count) {
    throw "No links deployed. Conflicting paths:`n$($conflicts -join "`n")"
}

# Check before pulling even if the current checkout needs no new links.
if ($CheckOnly -and !$probeDirectories.Count) { [void]$probeDirectories.Add($destination) }
foreach ($directory in $probeDirectories) {
    $probe = Join-Path $directory ([IO.Path]::GetRandomFileName())
    try {
        [void][IO.File]::CreateSymbolicLink($probe, $PSCommandPath)
    } catch {
        throw "Cannot create symbolic links in $directory. Check write access and Developer Mode. $($_.Exception.Message)"
    }
    [IO.File]::Delete($probe)
}
if ($CheckOnly) { return }

foreach ($directory in $directories) {
    [void][IO.Directory]::CreateDirectory($directory)
}
foreach ($link in $links.GetEnumerator()) {
    [void][IO.File]::CreateSymbolicLink($link.Key, $link.Value)
}
