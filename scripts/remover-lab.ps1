#Requires -Version 5.1
<#
.SYNOPSIS
  Remove TUDO que o criar-lab.ps1 criou:
    - as VMs SOC-Wazuh, SOC-Win11 e SOC-Ubuntu (com os discos e snapshots)
    - a rede NAT "SOC-LAB" (com o DHCP e os redirecionamentos de porta)
    - os ISOs registrados no VirtualBox que estao dentro da pasta do lab
    - a pasta D:\SOC-Lab inteira (downloads, logs, scripts)
  NAO desinstala o VirtualBox nem mexe em nenhuma outra VM sua.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File D:\SOC-Lab\scripts\remover-lab.ps1
  powershell -ExecutionPolicy Bypass -File D:\SOC-Lab\scripts\remover-lab.ps1 -ManterDownloads
  powershell -ExecutionPolicy Bypass -File D:\SOC-Lab\scripts\remover-lab.ps1 -Sim   # sem pedir confirmacao
#>
param(
  [string]$LabRoot = 'D:\SOC-Lab',
  [switch]$ManterDownloads,   # guarda D:\SOC-Lab\iso para recriar o lab sem baixar de novo
  [switch]$Sim
)
$ErrorActionPreference = 'Continue'

$VBox = Join-Path $env:ProgramFiles 'Oracle\VirtualBox\VBoxManage.exe'
if (-not (Test-Path $VBox)) {
  $alt = Get-Command VBoxManage.exe -ErrorAction SilentlyContinue
  if ($alt) { $VBox = $alt.Source } else { throw "VBoxManage.exe nao encontrado." }
}

$vms = @('SOC-Wazuh', 'SOC-Win11', 'SOC-Ubuntu')
$net = 'SOC-LAB'
$manifestPath = Join-Path $LabRoot 'lab-manifest.json'
if (Test-Path $manifestPath) {
  $m = Get-Content -Raw $manifestPath | ConvertFrom-Json
  if ($m.vms) { $vms = @($m.vms) }
  if ($m.natNetwork) { $net = $m.natNetwork }
}

Write-Host "Isto vai apagar:"
Write-Host ("  VMs: " + ($vms -join ', '))
Write-Host "  Rede NAT: $net"
if ($ManterDownloads) { Write-Host "  Pasta: $LabRoot (menos a subpasta iso)" } else { Write-Host "  Pasta: $LabRoot inteira" }
if (-not $Sim) {
  $r = Read-Host "Digite APAGAR para confirmar"
  if ($r -ne 'APAGAR') { Write-Host "Cancelado."; exit 1 }
}

# 1. VMs
$registered = & $VBox list vms
$running    = & $VBox list runningvms
foreach ($vm in $vms) {
  if (-not ($registered -match ('^"' + [regex]::Escape($vm) + '"'))) { Write-Host "$vm nao existe, ok"; continue }
  if ($running -match ('^"' + [regex]::Escape($vm) + '"')) {
    Write-Host "Desligando $vm"
    & $VBox controlvm $vm poweroff 2>&1 | Out-Null
    Start-Sleep -Seconds 5
  }
  Write-Host "Apagando $vm (discos e snapshots)"
  & $VBox unregistervm $vm --delete 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Warning "Nao consegui apagar $vm. Feche o VirtualBox e rode de novo." }
}

# 2. Rede NAT e DHCP
foreach ($line in (& $VBox list dhcpservers)) {
  if ($line -match '^NetworkName:\s+(.*' + [regex]::Escape($net) + ')\s*$') {
    & $VBox dhcpserver remove --network=$($Matches[1].Trim()) 2>&1 | Out-Null
  }
}
if ((& $VBox natnetwork list) -match ('Name:\s+' + [regex]::Escape($net) + '\s*$')) {
  Write-Host "Removendo rede NAT $net"
  & $VBox natnetwork stop --netname $net 2>&1 | Out-Null
  & $VBox natnetwork remove --netname $net 2>&1 | Out-Null
}

# 3. Midias (ISOs/discos) registradas que estejam dentro da pasta do lab
$root = [IO.Path]::GetFullPath($LabRoot).TrimEnd('\') + '\'
foreach ($kind in @('dvds', 'hdds')) {
  $uuid = $null
  foreach ($line in (& $VBox list $kind)) {
    if ($line -match '^UUID:\s+(\S+)') { $uuid = $Matches[1] }
    if ($line -match '^Location:\s+(.+)$' -and $uuid) {
      $loc = $Matches[1].Trim()
      if ($loc.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
        $type = if ($kind -eq 'dvds') { 'dvd' } else { 'disk' }
        Write-Host "Liberando midia $loc"
        & $VBox closemedium $type $uuid 2>&1 | Out-Null
      }
      $uuid = $null
    }
  }
}

# 4. Pasta do lab
if (Test-Path $LabRoot) {
  if ($ManterDownloads) {
    Get-ChildItem -Force $LabRoot | Where-Object { $_.Name -ne 'iso' } | Remove-Item -Recurse -Force
  } else {
    Remove-Item -Recurse -Force $LabRoot
  }
}
Write-Host "Lab removido. O VirtualBox continua instalado e suas outras VMs nao foram tocadas."
