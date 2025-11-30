<#
.SYNOPSIS
    Switches project references from TorchSharp-cpu to the appropriate TorchSharp-cuda package for the current OS.

.DESCRIPTION
    Scans all `.csproj` and `.fsproj` files under the repository `src` folder and replaces PackageReference Include="TorchSharp-cpu"
    with either `TorchSharp-cuda-windows` (on Windows) or `TorchSharp-cuda-linux` (on Linux/macOS).

    The script supports a preview mode (`-WhatIf`) which shows what would be changed without writing files.

.EXAMPLE
    # Preview changes
    .\TryUse-CUDA.ps1 -WhatIf

.EXAMPLE
    # Apply changes
    .\TryUse-CUDA.ps1
#>

param(
    [switch]$WhatIf
)

Set-StrictMode -Version Latest

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

try {
    $srcPath = Resolve-Path -Path (Join-Path $scriptDir '..\src') -ErrorAction Stop
} catch {
    Write-Error "Could not locate the 'src' directory relative to script location ($scriptDir). Ensure this script lives in the repository 'scripts' folder.";
    exit 2
}

# Determine OS - prefer env check for Windows, fall back to RuntimeInformation when available
# Use a local variable name that does not conflict with PS automatic variables in PowerShell Core
$AreWindows = $false
try {
    if ($env:OS -eq 'Windows_NT') { $AreWindows = $true }
    elseif ([System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Windows)) 
    { $AreWindows = $true }
} catch {
    # If any check fails, $AreWindows remains false and we treat as linux/macos
}

if ($AreWindows) {
    $cudaPackage = 'TorchSharp-cuda-windows'
} else {
    # Use the linux cuda package for both Linux and macOS per user request
    $cudaPackage = 'TorchSharp-cuda-linux'
}

Write-Host "Using CUDA package: $cudaPackage" -ForegroundColor Cyan
Write-Host "Scanning projects under: $($srcPath.Path)" -ForegroundColor DarkCyan

# Find both .csproj and .fsproj files under src
$projFiles = Get-ChildItem -Path $srcPath.Path -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
        $ext = $_.Extension
        if ($null -eq $ext) { return $false }
        $ext.ToLowerInvariant() -eq '.csproj' -or $ext.ToLowerInvariant() -eq '.fsproj'
    }
if (-not $projFiles) {
    Write-Host "No .csproj files found under src. Nothing to do." -ForegroundColor Yellow
    exit 0
}

$updated = @()

foreach ($file in $projFiles) {
    try {
        $content = Get-Content -Raw -Encoding UTF8 -ErrorAction Stop -LiteralPath $file.FullName
    } catch {
        Write-Warning "Failed to read $($file.FullName): $_"
        continue
    }

    # Replace Include="TorchSharp-cpu" and Include='TorchSharp-cpu' (case-insensitive)
    $new = $content -replace '(?i)Include\s*=\s*"TorchSharp-cpu"', "Include=`"$cudaPackage`""

    if ($new -ne $content) {
        if ($WhatIf) {
            Write-Host "[WhatIf] Would update: $($file.FullName)" -ForegroundColor Yellow
            $updated += $file.FullName
        } else {
            try {
                # Write the modified content back (preserve UTF8)
                Set-Content -LiteralPath $file.FullName -Value $new -Encoding UTF8 -Force
                Write-Host "Updated: $($file.FullName)" -ForegroundColor Green
                $updated += $file.FullName
            } catch {
                Write-Warning "Failed to write $($file.FullName): $_"
            }
        }
    } else {
        Write-Host "No change needed: $($file.FullName)" -ForegroundColor DarkGray
    }
}

if ($updated.Count -gt 0) {
    if ($WhatIf) {
        Write-Host "(WhatIf) $($updated.Count) project(s) would be updated." -ForegroundColor Yellow
    } else {
        Write-Host "Updated $($updated.Count) project(s)." -ForegroundColor Green
    }
} else {
    Write-Host "No projects were updated." -ForegroundColor Yellow
}

Write-Host "Done." -ForegroundColor Cyan
