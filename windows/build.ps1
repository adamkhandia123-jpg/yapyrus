# Builds Yapyrus for Windows into windows\out\Yapyrus. Needs the .NET 10 SDK (https://dotnet.microsoft.com/download).
#   .\build.ps1              Get the speech model, check it, and build the app
#   .\build.ps1 -Installer   Also make the installer, which needs Inno Setup 6 (https://jrsoftware.org/isdl.php)
param([switch]$Installer)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-Location $PSScriptRoot

# The speech model, from one exact version, checked against the fingerprints in speech.sha256.
$from = 'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/c71fb9dd741f3f98f5149db796c59affd29341f3'
New-Item -ItemType Directory -Force speech | Out-Null
foreach ($line in Get-Content speech.sha256) {
    $sum, $name = $line -split '\s+', 2
    $file = Join-Path speech $name
    if (-not (Test-Path $file) -or (Get-FileHash $file).Hash -ne $sum) {
        Write-Host "Downloading $name"
        Invoke-WebRequest "$from/$name" -OutFile $file
        if ((Get-FileHash $file).Hash -ne $sum) { throw "$name didn't download correctly. Run this again." }
    }
}

if (Test-Path out) { Remove-Item -Recurse -Force out }
dotnet publish App -c Release -r win-x64 --self-contained -p:PublishReadyToRun=true -o out\Yapyrus
if ($LASTEXITCODE) { throw "The app couldn't be built." }
Remove-Item out\Yapyrus\*.pdb
Copy-Item -Recurse speech out\Yapyrus\speech
Copy-Item ..\LICENSE, ..\THIRD-PARTY.md out\Yapyrus

if ($Installer) {
    $inno = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
    & $inno /Q installer.iss
    if ($LASTEXITCODE) { throw "The installer couldn't be made." }
    Get-Item out\Yapyrus-Setup.exe
}
