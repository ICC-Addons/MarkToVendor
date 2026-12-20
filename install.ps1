#Requires -Version 5.0
<#
.SYNOPSIS
    Copies Mark to Vendor into the WoW Forever AddOns folder.
#>
[CmdletBinding()]
param(
    [string]$AddOnsPath = 'H:\WOW Classic\World of Warcraft\_forever_\Interface\AddOns'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$source = Join-Path $PSScriptRoot 'MarkToVendor'
if (-not (Test-Path -LiteralPath $source)) {
    throw "MarkToVendor source folder not found at $source"
}

if (-not (Test-Path -LiteralPath $AddOnsPath)) {
    Write-Host "Creating AddOns folder: $AddOnsPath"
    New-Item -ItemType Directory -Path $AddOnsPath -Force | Out-Null
}

$destination = Join-Path $AddOnsPath 'MarkToVendor'
if (Test-Path -LiteralPath $destination) {
    Remove-Item -LiteralPath $destination -Recurse -Force
}

$legacy = Join-Path $AddOnsPath 'VendorMark'
if (Test-Path -LiteralPath $legacy) {
    Remove-Item -LiteralPath $legacy -Recurse -Force
}

Copy-Item -LiteralPath $source -Destination $destination -Recurse -Force
Write-Host "Installed Mark to Vendor to $destination"
Get-ChildItem -LiteralPath $destination -Recurse -File | ForEach-Object {
    Write-Host ("  " + $_.Name)
}
Write-Host ""
Write-Host "Restart World of Warcraft (or /reload), enable Mark to Vendor, then type /mtv help."
