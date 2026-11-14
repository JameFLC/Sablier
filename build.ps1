$BuildDir = Join-Path $PSScriptRoot "build"

Write-Host "Build directory creation"
New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

$ResourceFile = Join-Path $PSScriptRoot "app.rc"

odin build (Join-Path $PSScriptRoot "src") `
    -out:"$(Join-Path $BuildDir 'Atlas.exe')" `
    -debug `
    -resource:$ResourceFile `
    -extra-linker-flags:"/SUBSYSTEM:WINDOWS"
    # -define:TRACY_ENABLE=true
    # -o:speed 

    # For release build, remove the debug line and add:

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Build complete: $(Join-Path $BuildDir 'Atlas.exe')"