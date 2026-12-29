# Builds the Windows app into build\windows\x64\runner\Release and zips it as
# OfflineAI-<version>-windows-x64.zip. Run from anywhere on a Windows PC with
# Git, Flutter and Visual Studio 2022 ("Desktop development with C++").
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)

function Run {
    & $args[0] $args[1..($args.Count - 1)]
    if ($LASTEXITCODE -ne 0) { throw "Failed ($LASTEXITCODE): $args" }
}

# Same llama.cpp release as the Apple builds; llama_ffi_bindings.dart mirrors its llama.h.
$tag = (Select-String scripts\build_llama_framework.sh -Pattern 'LLAMA_TAG:-(b\d+)').Matches[0].Groups[1].Value
if (-not (Test-Path llama.cpp)) { Run git clone https://github.com/ggml-org/llama.cpp.git llama.cpp }
Run git -C llama.cpp fetch --tags --quiet
Run git -C llama.cpp -c advice.detachedHead=false checkout --quiet "refs/tags/$tag"

Run flutter pub get
Run flutter build windows --release

$version = (Select-String pubspec.yaml -Pattern '^version: ([^+\s]+)').Matches[0].Groups[1].Value
$zip = "OfflineAI-$version-windows-x64.zip"
# Not Compress-Archive: in Windows PowerShell 5.1 it writes backslashes into
# the paths, which unzip tools outside Windows get wrong.
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path $zip) { Remove-Item $zip }
[IO.Compression.ZipFile]::CreateFromDirectory((Resolve-Path build\windows\x64\runner\Release).Path, "$PWD\$zip")
Write-Host "Built $zip"
