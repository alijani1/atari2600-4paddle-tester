# run.ps1 - build the ROM, then launch it in the Stella emulator
# Usage:  .\run.ps1                    (builds + runs src\paddle4.asm)
#         .\run.ps1 src\other.asm
param(
    [string]$Src = "src\paddle4.asm"
)

$root = $PSScriptRoot
function Resolve-Local([string]$p) {
    if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $root $p }
}

$srcFull = Resolve-Local $Src
$Rom = Join-Path $root ("bin\" + [IO.Path]::GetFileNameWithoutExtension($srcFull) + ".bin")

# 1) Build the requested source first
& (Join-Path $root "build.ps1") -Src $srcFull -Out $Rom
if ($LASTEXITCODE -ne 0) { return }

# 2) Locate Stella. Set $env:STELLA to your Stella.exe to override auto-detect.
$stella = $env:STELLA
if (-not $stella) {
    $candidates = @(
        (Get-Command stella -ErrorAction SilentlyContinue).Source,
        "C:\Program Files\Stella\Stella.exe",
        "C:\Program Files\Stella\64-bit\Stella.exe",
        "C:\Program Files (x86)\Stella\Stella.exe",
        "$env:LOCALAPPDATA\Programs\Stella\Stella.exe"
    )
    $stella = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}

if (-not $stella) {
    Write-Host "Stella not found. Set it once with:" -ForegroundColor Yellow
    Write-Host '  $env:STELLA = "C:\path\to\Stella.exe"' -ForegroundColor Yellow
    return
}

Write-Host "Launching $Rom in Stella..." -ForegroundColor Cyan
& $stella $Rom
