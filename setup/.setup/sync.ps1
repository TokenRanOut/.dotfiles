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

function Plan-Item($source, $destination, $nearest) {
    if ($source.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Unexpected source link: $($source.FullName)"
    }
    $existing = Get-ExistingItem $destination
    if (!$source.PSIsContainer) {
        if (!$existing) {
            $links[$destination] = $source.FullName
            [void]$probeDirectories.Add($nearest)
        } elseif ($existing.PSIsContainer -or $existing.LinkType -ne 'SymbolicLink' -or $existing.ResolveLinkTarget($false).FullName -ne $source.FullName) {
            $conflicts.Add($destination)
        }
        return
    }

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

    foreach ($item in Get-ChildItem -LiteralPath $source.FullName -Force) {
        if ($item.Name -eq '.DS_Store') { continue }
        Plan-Item $item (Join-Path $destination $item.Name) $nearest
    }
}

:mappingLoop foreach ($entry in $mapping.GetEnumerator()) {
    $source = Get-Item -LiteralPath (Join-Path $repo $entry.Key) -Force
    $destination = [Environment]::ExpandEnvironmentVariables($entry.Value)
    $parentPath = Split-Path $destination
    # Inspect %USERPROFILE% and each descendant before looking up the next component.
    $nearest = $null
    foreach ($part in (Split-Path $entry.Value) -split '[/\\]') {
        $path = if ($nearest) { Join-Path $nearest $part } else { [Environment]::ExpandEnvironmentVariables($part) }
        $parent = Get-ExistingItem $path
        if (!$parent) {
            if (!$nearest) { throw "Missing USERPROFILE: $path" }
            $directories.Add($parentPath)
            break
        }
        if (!$parent.PSIsContainer -or $parent.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $conflicts.Add($path)
            continue mappingLoop
        }
        $nearest = $path
    }
    Plan-Item $source $destination $nearest

    # Check each mapping before pulling even when all its links already exist.
    if ($CheckOnly) {
        if ($source.PSIsContainer -and (Get-ExistingItem $destination)) { $nearest = $destination }
        [void]$probeDirectories.Add($nearest)
    }
}
if ($conflicts.Count) {
    throw "No links deployed. Conflicting paths:`n$($conflicts -join "`n")"
}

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
