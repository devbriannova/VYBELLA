param([Parameter(Mandatory=$true)][string]$ExecutablePath)
$resolved = (Resolve-Path -LiteralPath $ExecutablePath -ErrorAction Stop).Path
if (-not $resolved.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) { throw 'Provide the installed VYBELLA executable.' }
$scheme = 'social.vybella.vybella'
$root = "HKCU:\Software\Classes\$scheme"
New-Item -Path $root -Force | Out-Null
Set-Item -Path $root -Value 'URL:VYBELLA authentication callback'
New-ItemProperty -Path $root -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null
New-Item -Path "$root\shell\open\command" -Force | Out-Null
Set-Item -Path "$root\shell\open\command" -Value ('"' + $resolved + '" "%1"')
Write-Output 'Registered the per-user callback. Test the installed app OAuth return before accepting desktop authentication.'
