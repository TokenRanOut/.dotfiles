& {
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    if (!$IsWindows -or $PSVersionTable.PSVersion -lt [version]'7.2') {
        throw 'Run this installer in PowerShell 7.2+ on Windows.'
    }
    $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$git) {
        throw 'Install Git and make sure git is on PATH.'
    }
    $repo = Join-Path $env:USERPROFILE '.dotfiles'
    $ssh = 'git@github.com:TokenRanOut/.dotfiles.git'
    $https = 'https://github.com/TokenRanOut/.dotfiles.git'
    $sshConfig = 'core.sshCommand=ssh -o BatchMode=yes -o ConnectTimeout=8'

    # Test the current token, including permissions granted without Developer Mode.
    $probe = Join-Path $env:USERPROFILE ([IO.Path]::GetRandomFileName())
    try {
        [void][IO.File]::CreateSymbolicLink($probe, $git.Source)
    } catch {
        throw "Cannot create symbolic links in your profile. Enable Developer Mode or grant symlink permission. $($_.Exception.Message)"
    }
    [IO.File]::Delete($probe)

    if (Test-Path -LiteralPath $repo) {
        if ((Get-Item -LiteralPath $repo -Force).LinkType -or !(Test-Path -LiteralPath "$repo/.git")) {
            throw "Expected a Git checkout at $repo."
        }
        $origin = git -C $repo remote get-url origin
        if ($LASTEXITCODE -ne 0 -or $origin -cnotin $ssh, $https) {
            throw "Unexpected origin in $repo."
        }
        $changes = git -C $repo status --porcelain
        if ($LASTEXITCODE -ne 0 -or $changes) {
            throw "Cannot update $repo. Check git status and save local changes first."
        }
        $branch = git -C $repo branch --show-current
        if ($LASTEXITCODE -ne 0 -or $branch -cne 'master') {
            throw "Switch $repo to master before installing."
        }
        git -C $repo -c $sshConfig fetch --no-tags origin refs/heads/master
        if ($LASTEXITCODE -ne 0 -and $origin -ceq $ssh) {
            git -C $repo fetch --no-tags $https refs/heads/master
        }
        if ($LASTEXITCODE -ne 0) { throw 'Git fetch failed.' }
        git -C $repo merge-base --is-ancestor HEAD FETCH_HEAD
        if ($LASTEXITCODE -ne 0) { throw 'Local commits prevent a fast-forward to origin/master.' }
        git -C $repo merge --ff-only FETCH_HEAD
        if ($LASTEXITCODE -ne 0) { throw 'Git update failed.' }
    } else {
        git -c $sshConfig clone $ssh $repo
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'SSH clone failed. Retrying over HTTPS.'
            git clone $https $repo
        }
        if ($LASTEXITCODE -ne 0) { throw 'Git clone failed.' }
    }

    & "$repo/script/.script/bin/dotfile.ps1" init
}
