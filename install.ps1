$ErrorActionPreference = "Stop"

$Repo   = "YanisTrabelsi/MIVN"
$Branch = "main"
$Target = Join-Path $env:LOCALAPPDATA "nvim"
$TmpDir = Join-Path $env:TEMP ("mivn_" + [System.Guid]::NewGuid().ToString())
$Backup = $null

New-Item -ItemType Directory -Path $TmpDir | Out-Null

try {
    $ExtractedFolder = Join-Path $TmpDir "MIVN-$Branch"

    # With git, MIVN is cloned so it can update itself later (:MivnUpdate).
    # Without git, a snapshot is downloaded instead (no automatic updates).
    if (Get-Command git -ErrorAction SilentlyContinue) {
        Write-Host "==> Cloning MIVN ($Branch)..."
        git clone --quiet --branch $Branch "https://github.com/$Repo.git" $ExtractedFolder
        if ($LASTEXITCODE -ne 0) { throw "git clone failed" }
    }
    else {
        Write-Host "==> git not found: downloading a snapshot of MIVN ($Branch, no automatic updates)..."
        $ArchivePath = Join-Path $TmpDir "mivn.zip"
        Invoke-WebRequest -Uri "https://github.com/$Repo/archive/refs/heads/$Branch.zip" -OutFile $ArchivePath
        Expand-Archive -Path $ArchivePath -DestinationPath $TmpDir -Force
    }

    if (Test-Path $Target) {
        $Backup = "$Target.bak." + (Get-Date -Format "yyyyMMddHHmmss")
        Write-Host "==> Existing config found, backing it up to $Backup"
        Move-Item -Path $Target -Destination $Backup
    }

    New-Item -ItemType Directory -Path (Split-Path $Target -Parent) -Force | Out-Null
    Move-Item -Path $ExtractedFolder -Destination $Target

    Write-Host "==> MIVN installed to $Target"
    Write-Host "==> Launch 'nvim' to let lazy.nvim install the plugins."
}
catch {
    if ($Backup -and (Test-Path $Backup)) {
        if (Test-Path $Target) {
            Remove-Item -Path $Target -Recurse -Force
        }
        Move-Item -Path $Backup -Destination $Target
    }
    throw
}
finally {
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}
