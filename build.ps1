$BuildDir = "build"

# Create build directory if it doesn't exist
Write-Host "Build directory creation"
New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

# Copy resources
$source = Join-Path $PSScriptRoot "res"
Copy-Item -Path $source -Destination "$BuildDir" -Recurse -Force

# Build
odin build src `
    -out:"$BuildDir\Atlas.exe" `
    -extra-linker-flags:"/SUBSYSTEM:WINDOWS" `
    -debug

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Build complete: $BuildDir\Atlas.exe"