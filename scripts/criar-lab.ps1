#Requires -Version 5.1
<#
.SYNOPSIS
  Cria o lab de SOC N1 (versao enxuta) no VirtualBox, em segundo plano (headless).

  Maquinas (rede NAT "SOC-LAB", 10.10.10.0/24):
    SOC-Wazuh   10.10.10.10  SIEM (VM oficial .ova do Wazuh)
    SOC-Win11   10.10.10.20  Windows 11 Enterprise Evaluation + Sysmon + agente Wazuh
    SOC-Ubuntu  10.10.10.30  Ubuntu Server 24.04 + agente Wazuh + ferramentas de ataque (hydra, nmap)

  Acesso pelo seu PC (so em 127.0.0.1, nao fica exposto na sua rede):
    Painel Wazuh  https://localhost:8443
    Windows (RDP) localhost:33389
    Ubuntu (SSH)  ssh -p 2222 analista@localhost

  Tudo fica em D:\SOC-Lab. Para desfazer tudo: remover-lab.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File D:\SOC-Lab\scripts\criar-lab.ps1
  powershell -ExecutionPolicy Bypass -File D:\SOC-Lab\scripts\criar-lab.ps1 -WindowsIso "D:\Downloads\Win11_Eval.iso"
#>
param(
  [string]$LabRoot       = 'D:\SOC-Lab',
  [string]$WindowsIso    = '',   # ISO do Windows 11 Enterprise Evaluation ja baixado (opcional)
  [string]$WindowsIsoUrl = '',   # ou um link direto para ele (opcional)
  [string]$WazuhOvaUrl   = '',   # link do .ova do Wazuh (opcional; por padrao e lido da documentacao oficial)
  [string]$LabPassword   = 'SocLab@2026',
  [int]$MinFreeGB        = 80
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# ---------------------------------------------------------------- constantes
$Net        = 'SOC-LAB'
$NetCidr    = '10.10.10.0/24'
$IpWazuh    = '10.10.10.10'
$IpWin      = '10.10.10.20'
$IpUbuntu   = '10.10.10.30'
$VmWazuh    = 'SOC-Wazuh'
$VmWin      = 'SOC-Win11'
$VmUbuntu   = 'SOC-Ubuntu'
$LabUser    = 'analista'
$WinAdmin   = 'socadmin'   # conta Administrador interna (RID 500) renomeada, usada so para configurar via guestcontrol
$Dirs = @{
  Iso     = Join-Path $LabRoot 'iso'
  Vms     = Join-Path $LabRoot 'vms'
  Logs    = Join-Path $LabRoot 'logs'
  Scripts = Join-Path $LabRoot 'scripts'
  Tmp     = Join-Path $LabRoot 'tmp'
}
$Manifest = Join-Path $LabRoot 'lab-manifest.json'

# ---------------------------------------------------------------- utilitarios
$VBox = Join-Path $env:ProgramFiles 'Oracle\VirtualBox\VBoxManage.exe'
if (-not (Test-Path $VBox)) {
  $alt = Get-Command VBoxManage.exe -ErrorAction SilentlyContinue
  if ($alt) { $VBox = $alt.Source } else { throw "VBoxManage.exe nao encontrado. O VirtualBox esta instalado?" }
}

function Log([string]$m) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) }

function VB {
  $ErrorActionPreference = 'Continue'
  $out = & $VBox @args 2>&1
  if ($LASTEXITCODE -ne 0) { throw ("VBoxManage {0} falhou:`n{1}" -f ($args -join ' '), ($out | Out-String)) }
  return $out
}
function VBTry { $ErrorActionPreference = 'Continue'; & $VBox @args 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) }

function VmExists([string]$name) { return [bool]((& $VBox list vms) -match ('^"' + [regex]::Escape($name) + '"')) }
function VmRunning([string]$name) { return [bool]((& $VBox list runningvms) -match ('^"' + [regex]::Escape($name) + '"')) }

function Get-File([string]$url, [string]$dest) {
  if ((Test-Path $dest) -and ((Get-Item $dest).Length -gt 100MB)) { Log "Ja baixado: $dest"; return }
  Log "Baixando $url"
  $ErrorActionPreference = 'Continue'
  & curl.exe -sS -L --fail --retry 5 --retry-delay 10 -C - -o $dest $url
  if ($LASTEXITCODE -ne 0) { throw "Falha ao baixar $url" }
}

function Save-Manifest($data) { $data | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 $Manifest }

function Wait-Until([scriptblock]$cond, [int]$timeoutMin, [string]$what) {
  $deadline = (Get-Date).AddMinutes($timeoutMin)
  while ((Get-Date) -lt $deadline) {
    if (& $cond) { return }
    Start-Sleep -Seconds 30
  }
  throw "Tempo esgotado esperando: $what"
}

function GuestAdditionsUp([string]$vm) {
  $ErrorActionPreference = 'Continue'
  $v = & $VBox guestproperty get $vm '/VirtualBox/GuestAdd/Version' 2>$null
  return ($v -match 'Value:')
}

function GuestRun([string]$vm, [string]$user, [string]$exe, [string[]]$argv, [int]$timeoutMin = 60) {
  $ErrorActionPreference = 'Continue'
  $ms = $timeoutMin * 60000
  & $VBox guestcontrol $vm run --username $user --password $LabPassword --exe $exe --timeout $ms --wait-stdout --wait-stderr -- @argv 2>&1 | Out-Host
  return $LASTEXITCODE
}

function GuestCopy([string]$vm, [string]$user, [string]$src, [string]$destDir) {
  VB guestcontrol $vm mkdir --username $user --password $LabPassword --parents $destDir | Out-Null
  VB guestcontrol $vm copyto --username $user --password $LabPassword --target-directory $destDir $src | Out-Null
}

# ---------------------------------------------------------------- inicio
foreach ($d in $Dirs.Values) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
Start-Transcript -Path (Join-Path $Dirs.Logs ("criar-lab-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))) | Out-Null

$state = @{
  created     = (Get-Date).ToString('s')
  labRoot     = $LabRoot
  vms         = @($VmWazuh, $VmWin, $VmUbuntu)
  natNetwork  = $Net
  portForward = @('wazuh-https', 'win-rdp', 'ubuntu-ssh')
}
Save-Manifest $state

# ---- 1. pre-requisitos
$vbVer = (& $VBox --version).Trim()
Log "VirtualBox $vbVer"
if ([int]($vbVer.Split('.')[0]) -lt 7) { throw "Precisa do VirtualBox 7.0 ou mais novo (encontrado $vbVer)." }

$drive = (Split-Path -Qualifier $LabRoot).TrimEnd(':')
$freeGB = [math]::Round((Get-PSDrive $drive).Free / 1GB)
Log "Espaco livre em ${drive}: $freeGB GB"
if ($freeGB -lt $MinFreeGB) { throw "Precisa de pelo menos $MinFreeGB GB livres em ${drive}:." }

$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
if ($ramGB -ge 16)     { $memWazuh = 6144; $memWin = 4096; $memUbuntu = 1536; $parallel = $true }
elseif ($ramGB -ge 12) { $memWazuh = 4096; $memWin = 3072; $memUbuntu = 1024; $parallel = $true }
else                   { $memWazuh = 4096; $memWin = 3072; $memUbuntu = 1024; $parallel = $false }
Log "RAM do PC: $ramGB GB -> Wazuh $memWazuh MB, Windows $memWin MB, Ubuntu $memUbuntu MB (instalacao em paralelo: $parallel)"

# ---- 2. rede NAT
if (-not ((& $VBox natnetwork list) -match ('Name:\s+' + [regex]::Escape($Net) + '\s*$'))) {
  Log "Criando rede NAT $Net ($NetCidr)"
  VB natnetwork add --netname $Net --network $NetCidr --enable --dhcp on | Out-Null
}
foreach ($rule in @(
    "wazuh-https:tcp:[127.0.0.1]:8443:[$IpWazuh]:443",
    "win-rdp:tcp:[127.0.0.1]:33389:[$IpWin]:3389",
    "ubuntu-ssh:tcp:[127.0.0.1]:2222:[$IpUbuntu]:22")) {
  $name = $rule.Split(':')[0]
  VBTry natnetwork modify --netname $Net --port-forward-4 delete $name | Out-Null
  VB natnetwork modify --netname $Net --port-forward-4 $rule | Out-Null
}
VBTry natnetwork start --netname $Net | Out-Null

# nome do servidor DHCP dessa rede NAT (o VirtualBox costuma chama-lo pelo nome da rede)
$dhcpName = $null
foreach ($line in (& $VBox list dhcpservers)) {
  if ($line -match '^NetworkName:\s+(.*' + [regex]::Escape($Net) + ')\s*$') { $dhcpName = $Matches[1].Trim() }
}
if (-not $dhcpName) { $dhcpName = $Net }
Log "Servidor DHCP: $dhcpName"
VBTry dhcpserver modify --network=$dhcpName --lower-ip=10.10.10.100 --upper-ip=10.10.10.200 | Out-Null

function Set-FixedIp([string]$vm, [string]$ip) {
  if (-not (VBTry dhcpserver modify --network=$dhcpName --vm=$vm --nic=1 --fixed-address=$ip)) {
    Log "AVISO: nao consegui reservar $ip para $vm no DHCP. Confira com: VBoxManage list dhcpservers"
  }
}

# ---- 3. downloads
# 3a. Wazuh OVA
if (-not $WazuhOvaUrl) {
  $page = (Invoke-WebRequest -UseBasicParsing 'https://documentation.wazuh.com/current/deployment-options/virtual-machine/virtual-machine.html').Content
  $m = [regex]::Match($page, 'https://packages\.wazuh\.com/[^"''<>\s]+?\.ova')
  if (-not $m.Success) { throw "Nao achei o link do .ova na documentacao do Wazuh. Rode de novo com -WazuhOvaUrl <link>." }
  $WazuhOvaUrl = $m.Value
}
$wazuhVer = ([regex]::Match($WazuhOvaUrl, 'wazuh-(\d+\.\d+\.\d+)')).Groups[1].Value
Log "Wazuh OVA: $WazuhOvaUrl (versao $wazuhVer)"
$ova = Join-Path $Dirs.Iso (Split-Path -Leaf $WazuhOvaUrl)
Get-File $WazuhOvaUrl $ova

# 3b. Ubuntu Server 24.04 LTS (versao pontual mais recente, com verificacao de SHA256)
$sums = (Invoke-WebRequest -UseBasicParsing 'https://releases.ubuntu.com/24.04/SHA256SUMS').Content
$m = [regex]::Match($sums, '([0-9a-f]{64}) \*?(ubuntu-24\.04(?:\.\d+)?-live-server-amd64\.iso)')
if (-not $m.Success) { throw "Nao achei o ISO do Ubuntu Server 24.04 em releases.ubuntu.com." }
$ubuntuIso = Join-Path $Dirs.Iso $m.Groups[2].Value
Get-File ("https://releases.ubuntu.com/24.04/" + $m.Groups[2].Value) $ubuntuIso
Log "Verificando SHA256 do ISO do Ubuntu..."
if ((Get-FileHash -Algorithm SHA256 $ubuntuIso).Hash.ToLower() -ne $m.Groups[1].Value) {
  Remove-Item $ubuntuIso -Force
  throw "SHA256 do ISO do Ubuntu nao confere (arquivo apagado). Rode o script de novo."
}

# 3c. Windows 11 Enterprise Evaluation
$winLocale = 'pt_BR'
if (-not $WindowsIso) {
  if (-not $WindowsIsoUrl) {
    foreach ($c in @(@{ page = 'pt-br'; culture = 'pt-br'; locale = 'pt_BR' }, @{ page = 'en-us'; culture = 'en-us'; locale = 'en_US' })) {
      try {
        $html = (Invoke-WebRequest -UseBasicParsing ("https://www.microsoft.com/{0}/evalcenter/download-windows-11-enterprise" -f $c.page)).Content
        $links = [regex]::Matches($html, 'https://go\.microsoft\.com/fwlink/\?linkid=\d+[^"''<>\s]*') | ForEach-Object { $_.Value -replace '&amp;', '&' }
        $pick = $links | Where-Object { $_ -match ('culture=' + $c.culture) } | Select-Object -First 1
        if ($pick) { $WindowsIsoUrl = $pick; $winLocale = $c.locale; break }
      } catch { Log "Nao consegui ler a pagina de avaliacao ($($c.page)): $_" }
    }
  }
  if (-not $WindowsIsoUrl) {
    throw ("Nao achei o link do ISO do Windows 11 Enterprise Evaluation. Baixe em " +
      "https://www.microsoft.com/pt-br/evalcenter/download-windows-11-enterprise e rode de novo com -WindowsIso <caminho>.")
  }
  Log "Windows ISO: $WindowsIsoUrl"
  $WindowsIso = Join-Path $Dirs.Iso 'Win11_Enterprise_Eval.iso'
  Get-File $WindowsIsoUrl $WindowsIso
} elseif ($WindowsIso -notmatch 'pt[-_]?br') {
  Log "Usando ISO informado: $WindowsIso (se o idioma nao for pt-BR, o locale sera detectado abaixo)"
}
$ErrorActionPreference = 'Continue'
$detect = (& $VBox unattended detect --iso=$WindowsIso 2>&1) | Out-String
$ErrorActionPreference = 'Stop'
Log ("Deteccao do ISO do Windows:`n" + $detect)
if ($detect -match 'en-US' -and $detect -notmatch 'pt-BR') { $winLocale = 'en_US' }

# ---- 4. Wazuh
if (-not (VmExists $VmWazuh)) {
  Log "Importando $VmWazuh"
  VB import $ova --vsys 0 --vmname $VmWazuh --basefolder $Dirs.Vms --memory $memWazuh --cpus 2 | Out-Null
}
VB modifyvm $VmWazuh --nic1 natnetwork --nat-network1 $Net --graphicscontroller vmsvga | Out-Null

# ---- 5. criacao das VMs Windows e Ubuntu
function New-LabVm([string]$name, [string]$ostype, [int]$mem, [int]$cpus, [int]$diskMB, [bool]$efi) {
  if (VmExists $name) { Log "$name ja existe, pulando criacao"; return $false }
  Log "Criando $name"
  VB createvm --name $name --ostype $ostype --basefolder $Dirs.Vms --register | Out-Null
  VB modifyvm $name --memory $mem --cpus $cpus --vram 128 --nic1 natnetwork --nat-network1 $Net --graphicscontroller vmsvga --clipboard-mode disabled | Out-Null
  if ($efi) {
    VB modifyvm $name --firmware efi --tpm-type 2.0 --graphicscontroller vboxsvga | Out-Null
    if (VBTry modifynvram $name inituefivarstore) {
      VBTry modifynvram $name enrollmssignatures | Out-Null
      VBTry modifynvram $name enrollorclpk | Out-Null
      VBTry modifynvram $name secureboot --enable | Out-Null
    }
  }
  $disk = Join-Path (Join-Path $Dirs.Vms $name) "$name.vdi"
  VB createmedium disk --filename $disk --size $diskMB --format VDI | Out-Null
  VB storagectl $name --name SATA --add sata --controller IntelAhci --portcount 2 | Out-Null
  VB storageattach $name --storagectl SATA --port 0 --device 0 --type hdd --medium $disk | Out-Null
  return $true
}

# comando que roda como SYSTEM no fim da instalacao do Windows: ativa e renomeia o Administrador interno
$postWin = '$a=Get-LocalUser|?{$_.SID -like ''*-500''};' +
  '$a|Set-LocalUser -Password (ConvertTo-SecureString ''' + $LabPassword + ''' -AsPlainText -Force) -PasswordNeverExpires $true;' +
  '$a|Enable-LocalUser;$a|Rename-LocalUser -NewName ''' + $WinAdmin + ''''
$postWinEnc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($postWin))

function Prepare-Win {
  if (New-LabVm $VmWin 'Windows11_64' $memWin 2 65536 $true) {
    Log "Preparando instalacao automatica do Windows 11"
    VB unattended install $VmWin --iso=$WindowsIso --image-index=1 `
      --user=$LabUser --password=$LabPassword --full-user-name='Analista SOC' `
      --locale=$winLocale --country=BR --time-zone='E. South America Standard Time' `
      --hostname='win11-soc.lab.local' --install-additions `
      "--post-install-command=powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $postWinEnc" | Out-Null
  }
}

function Prepare-Ubuntu {
  if (New-LabVm $VmUbuntu 'Ubuntu_64' $memUbuntu 1 25600 $false) {
    Log "Preparando instalacao automatica do Ubuntu Server"
    VB unattended install $VmUbuntu --iso=$ubuntuIso `
      --user=$LabUser --password=$LabPassword --full-user-name='Analista SOC' `
      --locale=en_US --country=BR --time-zone='America/Sao_Paulo' `
      --hostname='ubuntu-soc.lab.local' --install-additions | Out-Null
  }
}

function Start-Vm([string]$vm) { if (-not (VmRunning $vm)) { Log "Ligando $vm (headless)"; VB startvm $vm --type headless | Out-Null } }

Prepare-Win
Prepare-Ubuntu

# IPs fixos no DHCP da rede NAT, depois reinicia a rede para aplicar (nenhuma VM ligada ainda)
$anyRunning = (VmRunning $VmWazuh) -or (VmRunning $VmWin) -or (VmRunning $VmUbuntu)
Set-FixedIp $VmWazuh $IpWazuh
Set-FixedIp $VmWin $IpWin
Set-FixedIp $VmUbuntu $IpUbuntu
if (-not $anyRunning) {
  VBTry natnetwork stop --netname $Net | Out-Null
  VBTry natnetwork start --netname $Net | Out-Null
}
Start-Vm $VmWazuh

# ---- 6. configuracao dentro das VMs
function Fill-Template([string]$file) {
  $t = Get-Content -Raw (Join-Path $PSScriptRoot $file)
  $t = $t.Replace('__MANAGER__', $IpWazuh).Replace('__WAZUH_VERSION__', $wazuhVer).Replace('__LAB_USER__', $LabUser)
  $out = Join-Path $Dirs.Tmp $file
  if ($file -like '*.sh') { [IO.File]::WriteAllText($out, ($t -replace "`r`n", "`n")) }
  else { [IO.File]::WriteAllText($out, $t, (New-Object Text.UTF8Encoding $true)) }
  return $out
}

function Configure-Win {
  Log "Esperando o Windows terminar de instalar..."
  Wait-Until { GuestAdditionsUp $VmWin } 120 'Guest Additions do Windows'
  Wait-Until { (GuestRun $VmWin $WinAdmin 'C:\Windows\System32\cmd.exe' @('cmd.exe', '/c', 'echo ok') 2) -eq 0 } 30 'login do socadmin no Windows'
  $f = Fill-Template 'setup-windows.ps1'
  GuestCopy $VmWin $WinAdmin $f 'C:\SOC-Lab-setup'
  Log "Configurando Windows (Sysmon, auditoria, agente Wazuh)"
  $rc = GuestRun $VmWin $WinAdmin 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' `
    @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'C:\SOC-Lab-setup\setup-windows.ps1') 45
  if ($rc -ne 0) { throw "setup-windows.ps1 terminou com erro ($rc). Veja C:\SOC-Lab-setup\setup.log dentro do Windows." }
}

function Configure-Ubuntu {
  Log "Esperando o Ubuntu terminar de instalar..."
  Wait-Until { GuestAdditionsUp $VmUbuntu } 90 'Guest Additions do Ubuntu'
  Wait-Until { (GuestRun $VmUbuntu $LabUser '/bin/true' @('true') 2) -eq 0 } 20 'login do analista no Ubuntu'
  $f = Fill-Template 'setup-ubuntu.sh'
  GuestCopy $VmUbuntu $LabUser $f "/home/$LabUser/soc-lab-setup"
  Log "Configurando Ubuntu (SSH, agente Wazuh, ferramentas)"
  $cmd = "echo '$LabPassword' | sudo -S bash /home/$LabUser/soc-lab-setup/setup-ubuntu.sh"
  $rc = GuestRun $VmUbuntu $LabUser '/bin/bash' @('bash', '-c', $cmd) 45
  if ($rc -ne 0) { throw "setup-ubuntu.sh terminou com erro ($rc). Veja /var/log/soc-lab-setup.log no Ubuntu." }
}

function Stop-Vm([string]$vm) {
  if (VmRunning $vm) {
    VBTry controlvm $vm acpipowerbutton | Out-Null
    try { Wait-Until { -not (VmRunning $vm) } 5 "desligar $vm" } catch { VBTry controlvm $vm poweroff | Out-Null }
  }
}

if ($parallel) {
  Start-Vm $VmWin
  Start-Vm $VmUbuntu
  Configure-Ubuntu
  Configure-Win
} else {
  Start-Vm $VmWin
  Configure-Win
  Stop-Vm $VmWin
  Start-Vm $VmUbuntu
  Configure-Ubuntu
}

# ---- 7. conferencia final
Log "Esperando o painel do Wazuh responder em https://localhost:8443 ..."
try {
  Wait-Until { (Test-NetConnection 127.0.0.1 -Port 8443 -WarningAction SilentlyContinue).TcpTestSucceeded } 20 'painel do Wazuh'
  Log "Painel do Wazuh no ar."
} catch { Log "AVISO: o painel ainda nao respondeu. Ele pode levar alguns minutos a mais." }

$state.finished = (Get-Date).ToString('s')
$state.wazuhVersion = $wazuhVer
Save-Manifest $state

Log "PRONTO. Dados de acesso:"
Log "  Painel Wazuh : https://localhost:8443  (usuario admin, senha admin; troque no primeiro acesso)"
Log "  Windows RDP  : mstsc /v:localhost:33389  (usuario $LabUser, senha $LabPassword)"
Log "  Ubuntu SSH   : ssh -p 2222 $LabUser@localhost  (senha $LabPassword)"
Log "  Desligar tudo: VBoxManage controlvm <nome> acpipowerbutton   |   Remover tudo: remover-lab.ps1"
Stop-Transcript | Out-Null
