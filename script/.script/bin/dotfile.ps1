#requires -Version 7.2
$ErrorActionPreference = 'Stop'
if ($args.Count -ne 1 -or $args[0] -notin 'init', 'link', 'stow', 'update') {
    throw 'Usage: dotfile {init|link|stow|update}'
}

$repo = (Get-Item -LiteralPath $PSScriptRoot).Parent.Parent.Parent.FullName
if ($args[0] -eq 'update') {
    & "$repo/setup/.setup/sync.ps1" -CheckOnly
    git -C $repo pull --ff-only
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if ($args[0] -eq 'init') {
    if (!$IsWindows) { throw 'Run init on Windows.' }
    if ($PSScriptRoot.Contains(';')) { throw 'Choose a checkout path without semicolons.' }
}

& "$repo/setup/.setup/sync.ps1"
if ($args[0] -eq 'init') {
    # Preserve unexpanded entries such as %USERPROFILE% in the user PATH.
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
    try {
        $path = $key.GetValue('Path', $null, 'DoNotExpandEnvironmentNames')
        $effectivePath = $key.GetValue('Path', '')
        if ($PSScriptRoot -notin ($effectivePath -split ';')) {
            $kind = if ($null -eq $path) { 'ExpandString' } else { $key.GetValueKind('Path') }
            $newPath = if ($path) { "$path;$PSScriptRoot" } else { $PSScriptRoot }
            $key.SetValue('Path', $newPath, $kind)
        }
    } finally {
        $key.Dispose()
    }
    if ($PSScriptRoot -notin ($env:Path -split ';')) {
        $env:Path += ";$PSScriptRoot"
    }
}

Write-Host 'Skills and AGENTS.md linked. Run dotfile update to refresh them.'
