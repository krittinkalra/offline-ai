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

# Windows releases share Android's version numbers (pubspec.yaml has the
# Apple ones).
$gradle = Get-Content android\app\build.gradle.kts -Raw
$version = [regex]::Match($gradle, 'versionName = "([^"]+)"').Groups[1].Value
$build = [regex]::Match($gradle, 'versionCode = (\d+)').Groups[1].Value

Run flutter pub get
Run flutter build windows --release --build-name "$version.0" --build-number $build

$zip = "OfflineAI-$version-windows-x64.zip"
# Entries are added one by one with "/" in their paths: Windows PowerShell's
# Compress-Archive and ZipFile.CreateFromDirectory both write "\", which
# unzip tools outside Windows get wrong.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$release = (Resolve-Path build\windows\x64\runner\Release).Path
if (Test-Path $zip) { Remove-Item $zip }
$archive = [IO.Compression.ZipFile]::Open("$PWD\$zip", 'Create')
try {
    Get-ChildItem $release -Recurse -File | ForEach-Object {
        $name = $_.FullName.Substring($release.Length + 1).Replace('\', '/')
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $_.FullName, $name, 'Optimal')
    }
} finally {
    $archive.Dispose()
}
Write-Host "Built $zip"
