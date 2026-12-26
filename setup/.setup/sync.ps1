#requires -Version 7.2
$ErrorActionPreference = 'Stop'
if (-not $env:USERPROFILE) { throw 'USERPROFILE is required.' }

$repo = Split-Path (Split-Path $PSScriptRoot)
$mapping = Get-Content -Raw -LiteralPath "$PSScriptRoot/windows.json" | ConvertFrom-Json -AsHashtable
$conflicts = [System.Collections.Generic.List[string]]::new()

function Sync-SkillDirectory($source, $destination) {
    $existing = Get-Item -LiteralPath $destination -Force -ErrorAction Ignore
    if ($existing -and (!$existing.PSIsContainer -or $existing.LinkType)) {
        $conflicts.Add($destination)
        return
    }
    [void][IO.Directory]::CreateDirectory($destination)

    foreach ($item in Get-ChildItem -LiteralPath $source -Force) {
        if ($item.Name -eq '.DS_Store') { continue }
        $path = Join-Path $destination $item.Name
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Unexpected source link: $($item.FullName)"
        }
        if ($item.PSIsContainer) {
            Sync-SkillDirectory $item.FullName $path
            continue
        }
        $file = Get-Item -LiteralPath $path -Force -ErrorAction Ignore
        if (!$file) {
            [void][IO.File]::CreateSymbolicLink($path, $item.FullName)
        } elseif ($file.LinkType -ne 'SymbolicLink' -or $file.ResolveLinkTarget($false).FullName -ne $item.FullName) {
            $conflicts.Add($path)
        }
    }
}

foreach ($entry in $mapping.GetEnumerator()) {
    $source = Join-Path $repo $entry.Key
    $destination = [Environment]::ExpandEnvironmentVariables($entry.Value)
    $parent = Get-Item -LiteralPath (Split-Path $destination) -Force -ErrorAction Ignore
    if ($parent -and (!$parent.PSIsContainer -or $parent.LinkType)) {
        $conflicts.Add($parent.FullName)
        continue
    }
    Sync-SkillDirectory $source $destination
}
if ($conflicts.Count) {
    throw "Kept conflicting paths unchanged:`n$($conflicts -join "`n")"
}
