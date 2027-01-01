<#
.SYNOPSIS
    Copies a file to a backup location whenever its content hash changes.

.DESCRIPTION
    Periodically computes the SHA-256 hash of SourcePath using Get-FileHash and
    copies the file to DestinationPath only when the destination does not exist
    or has a different hash.

.PARAMETER SourcePath
    Path to the source file to monitor.

.PARAMETER DestinationPath
    Destination file path or existing backup directory.

.PARAMETER Seconds
    Polling interval in seconds between checks. Default 300.

.PARAMETER Once
    Perform a single check/copy cycle and exit instead of looping.

.EXAMPLE
    .\Copy-FileOnChange.ps1 -SourcePath "C:\Users\User\Documents\MyFile.txt" -DestinationPath "D:\MyFile.txt"

.EXAMPLE
    .\Copy-FileOnChange.ps1 -SourcePath ".\notes.txt" -DestinationPath "D:\Backups\" -Seconds 60

.EXAMPLE
    .\Copy-FileOnChange.ps1 -SourcePath ".\notes.txt" -DestinationPath "D:\Backups\notes.txt" -Once
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$SourcePath,

    [Parameter(Mandatory)]
    [string]$DestinationPath,

    [ValidateRange(1, [int]::MaxValue)]
    [int]$Seconds = 300,

    [switch]$Once
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Copy-FileIfChanged {
    param(
        [Parameter(Mandatory)]
        [string]$Source,

        [Parameter(Mandatory)]
        [string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        Write-Warning "Source file not found: '$Source'."
        return $false
    }

    $targetPath = $Destination
    if (Test-Path -LiteralPath $Destination -PathType Container) {
        $targetPath = Join-Path -Path $Destination -ChildPath (Split-Path -Path $Source -Leaf)
    }

    $sourceHash = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash
    if (Test-Path -LiteralPath $targetPath -PathType Leaf) {
        $destHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
        if ($sourceHash -eq $destHash) {
            return $false
        }
    }

    $targetDir = Split-Path -Path $targetPath -Parent
    if ($targetDir -and -not (Test-Path -LiteralPath $targetDir)) {
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    }

    Copy-Item -LiteralPath $Source -Destination $targetPath -Force
    Write-Host "Copied '$Source' to '$targetPath' (SHA256: $sourceHash)" -ForegroundColor Green
    return $true
}

do {
    $null = Copy-FileIfChanged -Source $SourcePath -Destination $DestinationPath
    if ($Once) {
        break
    }
    Start-Sleep -Seconds $Seconds
} while ($true)
