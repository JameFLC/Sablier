$BuildDir = Join-Path $PSScriptRoot "build"

Write-Host "Build directory creation"
New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

$ResourceFile = Join-Path $PSScriptRoot "app.rc"

odin build (Join-Path $PSScriptRoot "src") `
    -out:"$(Join-Path $BuildDir 'Sablier.exe')" `
    -resource:$ResourceFile `
    -debug `
    -subsystem:windows
    # -o:speed `
    # -define:TRACY_ENABLE=true `

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Build complete: $(Join-Path $BuildDir 'Sablier.exe')"