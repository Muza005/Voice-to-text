# Local build for the QA pass: configure, build, run tests and bundle a runnable copy.
# Usage (PowerShell, from anywhere):
#   & C:\Users\azimo\OneDrive\Desktop\Voice-to-text-src\qa\build.ps1            # build + tests + bundle
#   & ...\qa\build.ps1 -NoTests                                                   # skip ctest
# Result: build in <repo>\build\qa, runnable program in <repo>\build\qa-dist\voicetotext.exe
param([switch]$NoTests)
$ErrorActionPreference = 'Stop'
$repo  = Split-Path -Parent $PSScriptRoot
$qt    = 'C:\Qt\6.8.3\msvc2022_64'
$ninja = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\Ninja-build.Ninja_Microsoft.Winget.Source_8wekyb3d8bbwe'
$vcvars = @(
  'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat',
  'C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat'
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $vcvars) { throw 'vcvars64.bat not found: Visual Studio Build Tools are not installed yet' }
if (-not (Test-Path "$qt\bin\qmake.exe")) { throw "Qt not found at $qt" }

# import the MSVC environment into this PowerShell (vcvars needs vswhere on PATH, else it writes to stderr
# and Windows PowerShell 5.1 turns that into a terminating error)
$env:PATH = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer;$env:PATH"
$ErrorActionPreference = 'Continue'
cmd /c "`"$vcvars`" >nul && set" | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { Set-Item "env:$($matches[1])" $matches[2] } }
$env:PATH = "$qt\bin;$ninja;C:\Program Files\CMake\bin;$env:PATH"
$ErrorActionPreference = 'Stop'

$build = Join-Path $repo 'build\qa'
$dist  = Join-Path $repo 'build\qa-dist'
cmake -S $repo -B $build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DVT_BUILD_TESTS=ON "-DCMAKE_PREFIX_PATH=$qt"
if ($LASTEXITCODE) { throw 'configure failed' }
cmake --build $build
if ($LASTEXITCODE) { throw 'build failed' }
if (-not $NoTests) {
  $env:QT_QPA_PLATFORM = 'offscreen'
  ctest --test-dir $build --output-on-failure
  $t = $LASTEXITCODE
  Remove-Item Env:QT_QPA_PLATFORM
  if ($t) { throw 'tests failed' }
}
# runnable copy (the user's own copy in Desktop\прграмма is never touched)
$exe = Get-ChildItem $build -Recurse -Filter voicetotext.exe | Select-Object -First 1
New-Item -ItemType Directory -Force $dist | Out-Null
Get-Process voicetotext -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dist*" } | Stop-Process -Force
Copy-Item $exe.FullName $dist -Force
windeployqt --no-translations --qmldir (Join-Path $repo 'src\ui\qml') (Join-Path $dist 'voicetotext.exe') | Out-Null
Get-ChildItem $build -Recurse -Filter *.dll | Where-Object { $_.Directory.FullName -notlike '*CMakeFiles*' -and $_.Name -notlike 'Qt6*' } | Copy-Item -Destination $dist -Force
Write-Output "OK: $dist\voicetotext.exe"
