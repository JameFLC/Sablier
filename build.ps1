$BuildDir = Join-Path $PSScriptRoot "build"

Write-Host "Build directory creation"
New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

$source = Join-Path $PSScriptRoot "res"
Copy-Item -Path $source -Destination $BuildDir -Recurse -Force

$ResourceFile = Join-Path $PSScriptRoot "app.rc"

odin build (Join-Path $PSScriptRoot "src") `
    -out:"$(Join-Path $BuildDir 'Atlas.exe')" `
    -extra-linker-flags:"/SUBSYSTEM:WINDOWS" `
    -debug `
    -resource:$ResourceFile

    # For release build, remove the debug line and add:
    # -o:speed `

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Build complete: $(Join-Path $BuildDir 'Atlas.exe')"