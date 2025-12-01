<#
.SYNOPSIS
    Downloads common datasets (MNIST, CIFAR10, WikiText-2, AG_NEWS) into the user's Downloads folder.

.DESCRIPTION
    The script downloads the following datasets into subfolders
    of the OS user's Downloads directory:
      - MNIST -> Downloads\mnist
      - CIFAR-10 (binary) -> Downloads\CIFAR10
      - WikiText-2 (raw) -> Downloads\wikitext-2-v1
      - AG_NEWS (CSV) -> Downloads\AG_NEWS

    It will skip files that already exist. By default it performs the actions; use -WhatIf
    to preview which files would be downloaded/extracted without writing.

.PARAMETER WhatIf
    When supplied, the script will only show the actions it would take without modifying files.

.EXAMPLE
    # Preview
    .\Download-Dataset.ps1 -WhatIf

.EXAMPLE
    # Download
    .\Download-Dataset.ps1
#>

param(
    [switch]$WhatIf,
    [switch]$SkipCertificateCheck = $true
)

Set-StrictMode -Version Latest

function Write-Info([string]$s) { Write-Host $s -ForegroundColor Cyan }
function Write-Warn([string]$s) { Write-Host $s -ForegroundColor Yellow }
function Write-OK([string]$s) { Write-Host $s -ForegroundColor Green }

$homeDir = if ($env:HOME) { $env:HOME } elseif ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
$downloads = Join-Path $homeDir 'Downloads'

if (-not (Test-Path $downloads)) {
    Write-Warn "Downloads folder not found at $downloads. Creating it.";
    if (-not $WhatIf) { New-Item -ItemType Directory -Path $downloads -Force | Out-Null }
}

function Save-File([string]$url, [string]$outPath) {
    if (Test-Path $outPath) {
        Write-Info "Exists: $outPath"
        return $true
    }

    Write-Info "Downloading: $url -> $outPath"
    if ($WhatIf) { return $true }

    try {
        Invoke-WebRequest -Uri $url -OutFile $outPath -UseBasicParsing -ErrorAction Stop
        return $true
    } catch {
        Write-Warn "Failed to download $url : $_"
        if ($SkipCertificateCheck) {
            Write-Warn "Retrying download with certificate validation disabled (insecure). Use this only if you trust the source."
            # Temporarily disable certificate validation
            try {
                $oldCallback = [System.Net.ServicePointManager]::ServerCertificateValidationCallback
            } catch {
                $oldCallback = $null
            }

            try {
                [System.Net.ServicePointManager]::ServerCertificateValidationCallback = { param($sender,$cert,$chain,$errors) return $true }
                try {
                    Invoke-WebRequest -Uri $url -OutFile $outPath -UseBasicParsing -ErrorAction Stop
                    return $true
                } catch {
                    Write-Warn "Retry (insecure) failed: $_"
                    # As a last resort, try using system curl (if available) with --insecure/-k to bypass cert checks
                    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
                    if ($null -ne $curl) {
                        Write-Warn "Attempting download with curl (--insecure)."
                        & $curl.Source -L -k -o $outPath $url
                        if ($LASTEXITCODE -eq 0 -and (Test-Path $outPath)) {
                            Write-Info "Downloaded with curl: $outPath"
                            return $true
                        } else {
                            Write-Warn "curl download failed (exit: $LASTEXITCODE)."
                        }
                    }
                    return $false
                }
            } finally {
                # Restore previous callback if available
                try {
                    if ($oldCallback -ne $null) { [System.Net.ServicePointManager]::ServerCertificateValidationCallback = $oldCallback }
                    else { [System.Net.ServicePointManager]::ServerCertificateValidationCallback = $null }
                } catch {
                    # ignore
                }
            }
        }
        return $false
    }
}

function Check-DownloadFileExists([string]$path) {
    if (Test-Path $path) {
            Write-Info "Downloaded file: $($f.out)."
            return $true
        } else {
            Write-Error "Download file $($f.out) failed."
            return $false
        }
}

# Keep track of any download failures
$isDownloadFailed = $false

### MNIST
$mnistDir = Join-Path $downloads 'mnist'
if (-not (Test-Path $mnistDir)) { if (-not $WhatIf) { New-Item -ItemType Directory -Path $mnistDir -Force | Out-Null } }

$mnistBase = 'https://raw.githubusercontent.com/zalandoresearch/fashion-mnist/master/data/fashion'
$mnistFiles = @(
    @{ url = "$mnistBase/train-images-idx3-ubyte.gz"; out = Join-Path $mnistDir 'train-images-idx3-ubyte.gz'},
    @{ url = "$mnistBase/train-labels-idx1-ubyte.gz"; out = Join-Path $mnistDir 'train-labels-idx1-ubyte.gz'},
    @{ url = "$mnistBase/t10k-images-idx3-ubyte.gz"; out = Join-Path $mnistDir 't10k-images-idx3-ubyte.gz'},
    @{ url = "$mnistBase/t10k-labels-idx1-ubyte.gz"; out = Join-Path $mnistDir 't10k-labels-idx1-ubyte.gz'}
)

foreach ($f in $mnistFiles) {
    if (Test-Path $f.out) {
        Write-Info "Exists: $($f.out)"
        continue
    }
    if (Save-File $f.url $f.out) {
        if (-not (Check-DownloadFileExists $f.out)) {
            $isDownloadFailed = $true
        }
    }
    else {
        $isDownloadFailed = $true
    }
}

### CIFAR-10 (binary)
$cifarDir = Join-Path $downloads 'CIFAR10'
if (-not (Test-Path $cifarDir)) { if (-not $WhatIf) { New-Item -ItemType Directory -Path $cifarDir -Force | Out-Null } }

$cifarUrl = 'https://www.cs.toronto.edu/~kriz/cifar-10-binary.tar.gz'
$cifarTar = Join-Path $cifarDir 'cifar-10-binary.tar.gz'
if (Test-Path $cifarTar) {
    Write-Info "Exists: $($cifarTar)"
}
elseif (Save-File $cifarUrl $cifarTar) {
    if (-not (Check-DownloadFileExists $cifarTar)) {
        $isDownloadFailed = $true
    }
} else {
    $isDownloadFailed = $true
}

### WikiText-2
$wikiDir = Join-Path $downloads 'wikitext-2-v1'
if (-not (Test-Path $wikiDir)) { if (-not $WhatIf) { New-Item -ItemType Directory -Path $wikiDir -Force | Out-Null } }

$wikiUrl = 'https://research.metamind.io.s3.amazonaws.com/wikitext/wikitext-2-raw-v1.zip'
$wikiZip = Join-Path $wikiDir 'wikitext-2-v1.zip'
if (Test-Path $wikiZip) {
    Write-Info "Exists: $($wikiZip)"
}
elseif (Save-File $wikiUrl $wikiZip) {
    if (-not (Check-DownloadFileExists $wikiZip)) {
        $isDownloadFailed = $true
    }
} else {
    $isDownloadFailed = $true
}

### AG_NEWS (CSV)
$agDir = Join-Path $downloads 'AG_NEWS'
if (-not (Test-Path $agDir)) { if (-not $WhatIf) { New-Item -ItemType Directory -Path $agDir -Force | Out-Null } }

$agTrain = 'https://raw.githubusercontent.com/mhjabreel/CharCnn_Keras/master/data/ag_news_csv/train.csv'
$agTest = 'https://raw.githubusercontent.com/mhjabreel/CharCnn_Keras/master/data/ag_news_csv/test.csv'

$agTrainOut = Join-Path $agDir 'train.csv'
$agTestOut = Join-Path $agDir 'test.csv'

if (Test-Path $agTrainOut) {
    Write-Info "Exists: $($agTrainOut)"
}
elseif (Save-File $agTrain $agTrainOut) {
    if (-not (Check-DownloadFileExists $agTrainOut)) {
        $isDownloadFailed = $true
    }
} else {
    $isDownloadFailed = $true
}


if (Test-Path $agTestOut) {
    Write-Info "Exists: $($agTestOut)"
}
elseif (Save-File $agTest $agTestOut) {
    if (-not (Check-DownloadFileExists $agTestOut)) {
        $isDownloadFailed = $true
    }
} else {
    $isDownloadFailed = $true
}

if ($isDownloadFailed) {
    Write-Warn "Some dataset downloads failed. Please check the messages above."
} else {
    Write-OK "All dataset download attempts completed. Check $downloads for results."
}