# Verifies WolfMail Windows executables and installers, smoke-tests the NSIS setup
# silent install/uninstall, and creates the portable Windows .zip bundle.
# Modeled on WolfViewer's .github/scripts/wolfviewer-sign-windows.ps1 and WolfBasic's
# Windows NSIS smoke test.

param(
    [Parameter(Mandatory)]
    [string]$Version,

    [switch]$RequireSigned,

    [string]$SubjectCn = 'IntelligentWolf Ltd'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-Signed([string]$File) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) {
        throw "cannot verify signature: $File does not exist"
    }
    $sig = Get-AuthenticodeSignature -LiteralPath $File
    if ($sig.Status -ne 'Valid') {
        throw "$File signature is $($sig.Status): $($sig.StatusMessage)"
    }
    $cn = $sig.SignerCertificate.GetNameInfo(
        [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
    if ($cn -ne $SubjectCn) {
        throw "$File is signed by '$cn', expected '$SubjectCn'"
    }
    if ($null -eq $sig.TimeStamperCertificate) {
        throw "$File has no timestamp"
    }
    Write-Host "signed OK: $File ($cn)"
}

$nsisExe = Get-ChildItem -Path "target/release/bundle/nsis" -Filter "*_x64-setup.exe" | Select-Object -First 1
if (-not $nsisExe) {
    throw "missing NSIS setup installer in target/release/bundle/nsis"
}

$msiFile = Get-ChildItem -Path "target/release/bundle/msi" -Filter "*_x64_en-US.msi" | Select-Object -First 1
if (-not $msiFile) {
    throw "missing MSI installer in target/release/bundle/msi"
}

Write-Host "Found NSIS:   $($nsisExe.FullName)"
Write-Host "Found MSI:    $($msiFile.FullName)"

# Note: tauri-bundler signs wolfmail.exe before packing MSI/NSIS and restores the
# unsigned target/release/wolfmail.exe afterward, so verify the installer packages
# and the installed binary extracted from NSIS (and package that signed binary into the zip).
if ($RequireSigned) {
    Assert-Signed $nsisExe.FullName
    Assert-Signed $msiFile.FullName
}

# NSIS Setup silent install & uninstall smoke test (do NOT pass /R so GUI never launches).
$testDir = Join-Path $env:RUNNER_TEMP "wolfmail-install-test"
if (Test-Path -LiteralPath $testDir) {
    Remove-Item -Recurse -Force -LiteralPath $testDir
}

Write-Host "Smoke testing NSIS silent install to $testDir ..."
$iproc = Start-Process -FilePath $nsisExe.FullName -ArgumentList "/S", "/D=$testDir" -Wait -PassThru
if ($iproc.ExitCode -ne 0) {
    throw "Silent install failed with exit code $($iproc.ExitCode)"
}

$installedExe = Join-Path $testDir "wolfmail.exe"
$installedUninst = Join-Path $testDir "uninstall.exe"
foreach ($f in @($installedExe, $installedUninst)) {
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) {
        throw "Missing installed file: $f"
    }
}

if ($RequireSigned) {
    Assert-Signed $installedExe
    Assert-Signed $installedUninst
}

# Portable Windows .zip bundle (uses the signed wolfmail.exe extracted from NSIS).
$stageRoot = "dist-win"
$stageDir = Join-Path $stageRoot "wolfmail-$Version-windows-x86_64"
$zipPath = Join-Path $stageRoot "wolfmail-$Version-windows-x86_64.zip"
if (Test-Path -LiteralPath $stageRoot) {
    Remove-Item -Recurse -Force -LiteralPath $stageRoot
}
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null

Copy-Item -LiteralPath $installedExe -Destination (Join-Path $stageDir "wolfmail.exe")
Copy-Item -LiteralPath "README.md" -Destination (Join-Path $stageDir "README.md")
Copy-Item -LiteralPath "LICENSE" -Destination (Join-Path $stageDir "LICENSE")
Copy-Item -LiteralPath "src-tauri/icons/icon.ico" -Destination (Join-Path $stageDir "wolfmail.ico")

Compress-Archive -Path $stageDir -DestinationPath $zipPath -Force
$zipItem = Get-Item -LiteralPath $zipPath
if ($zipItem.Length -le 0) {
    throw "Portable zip bundle is empty: $zipPath"
}
Write-Host "Created portable Windows zip: $zipPath ($($zipItem.Length) bytes)"

Write-Host "Smoke testing NSIS silent uninstall from $testDir ..."
$uproc = Start-Process -FilePath $installedUninst -ArgumentList "/S" -Wait -PassThru
if ($uproc.ExitCode -ne 0) {
    throw "Silent uninstall failed with exit code $($uproc.ExitCode)"
}

for ($i = 0; $i -lt 30; $i++) {
    if (-not (Test-Path -LiteralPath $installedExe)) { break }
    Start-Sleep -Milliseconds 500
}
if (Test-Path -LiteralPath $installedExe) {
    throw "Uninstall left wolfmail.exe behind in $testDir"
}
if (Test-Path -LiteralPath $testDir) {
    Remove-Item -Recurse -Force -LiteralPath $testDir -ErrorAction SilentlyContinue
}
Write-Host "NSIS silent install/uninstall smoke test OK"
