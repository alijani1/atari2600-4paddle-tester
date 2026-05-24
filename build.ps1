# build.ps1 - assemble the Atari 2600 ROM with DASM
# Usage:  .\build.ps1                  (builds src\paddle4.asm -> bin\paddle4.bin)
#         .\build.ps1 src\other.asm    (-> bin\other.bin)
#         .\build.ps1 C:\full\path.asm (absolute paths ok)
param(
    [string]$Src = "src\paddle4.asm",
    [string]$Out = ""
)

$root = $PSScriptRoot
function Resolve-Local([string]$p) {
    if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $root $p }
}

$srcFull = Resolve-Local $Src
if (-not $Out) { $Out = "bin\" + [IO.Path]::GetFileNameWithoutExtension($srcFull) + ".bin" }
$outFull = Resolve-Local $Out

$outDir = Split-Path $outFull -Parent
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }

$dasm = Join-Path $root "tools\dasm.exe"
$lst  = [IO.Path]::ChangeExtension($outFull, ".lst")
$sym  = [IO.Path]::ChangeExtension($outFull, ".sym")

& $dasm $srcFull `
    "-I$(Join-Path $root 'include')" `
    -f3 `
    "-o$outFull" `
    "-l$lst" `
    "-s$sym"

if ($LASTEXITCODE -eq 0) {
    $size = (Get-Item $outFull).Length
    Write-Host "OK  ->  $outFull  ($size bytes)" -ForegroundColor Green
} else {
    Write-Host "BUILD FAILED (dasm exit $LASTEXITCODE)" -ForegroundColor Red
}
