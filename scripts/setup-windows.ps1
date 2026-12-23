# Roda DENTRO do Windows 11 do lab (chamado pelo criar-lab.ps1 via guestcontrol, como socadmin).
# Configura: rede privada + RDP/SMB, politicas de auditoria, log de linha de comando e PowerShell,
# Sysmon (config SwiftOnSecurity) e agente Wazuh coletando Sysmon e Defender.
$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
$Manager  = '__MANAGER__'
$WazuhVer = '__WAZUH_VERSION__'
$Work     = 'C:\SOC-Lab-setup'
New-Item -ItemType Directory -Force -Path $Work | Out-Null
Start-Transcript -Path "$Work\setup.log" -Append | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# 1. Rede privada, RDP e compartilhamento (alvos dos exercicios de forca bruta)
Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
Enable-NetFirewallRule -Group '@FirewallAPI.dll,-28752'   # Area de Trabalho Remota
Enable-NetFirewallRule -Group '@FirewallAPI.dll,-28502'   # Compartilhamento de Arquivos e Impressoras

# 2. Auditoria (GUIDs para funcionar em qualquer idioma)
$sub = @{
  '{0CCE9215-69AE-11D9-BED3-505054503030}' = 'Logon'
  '{0CCE9217-69AE-11D9-BED3-505054503030}' = 'Bloqueio de conta'
  '{0CCE9235-69AE-11D9-BED3-505054503030}' = 'Gerenciamento de contas de usuario'
  '{0CCE9237-69AE-11D9-BED3-505054503030}' = 'Gerenciamento de grupos de seguranca'
  '{0CCE922B-69AE-11D9-BED3-505054503030}' = 'Criacao de processos'
  '{0CCE9227-69AE-11D9-BED3-505054503030}' = 'Outros eventos de acesso a objetos (tarefas agendadas)'
}
foreach ($g in $sub.Keys) { auditpol /set /subcategory:"$g" /success:enable /failure:enable | Out-Null }
$audit = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit'
New-Item -Force $audit | Out-Null
Set-ItemProperty $audit -Name ProcessCreationIncludeCmdLine_Enabled -Value 1 -Type DWord
$sbl = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'
New-Item -Force $sbl | Out-Null
Set-ItemProperty $sbl -Name EnableScriptBlockLogging -Value 1 -Type DWord

# 3. Sysmon
if (-not (Get-Service Sysmon64 -ErrorAction SilentlyContinue)) {
  Invoke-WebRequest -UseBasicParsing 'https://download.sysinternals.com/files/Sysmon.zip' -OutFile "$Work\Sysmon.zip"
  Expand-Archive -Force "$Work\Sysmon.zip" "$Work\Sysmon"
  Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml' -OutFile "$Work\sysmonconfig.xml"
  & "$Work\Sysmon\Sysmon64.exe" -accepteula -i "$Work\sysmonconfig.xml"
  if ($LASTEXITCODE -ne 0) { throw "Falha ao instalar o Sysmon ($LASTEXITCODE)" }
}

# 4. Agente Wazuh (mesma versao do servidor)
if (-not (Get-Service WazuhSvc -ErrorAction SilentlyContinue)) {
  $msi = "$Work\wazuh-agent.msi"
  Invoke-WebRequest -UseBasicParsing "https://packages.wazuh.com/4.x/windows/wazuh-agent-$WazuhVer-1.msi" -OutFile $msi
  $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList @('/i', "`"$msi`"", '/q',
    "WAZUH_MANAGER=$Manager", "WAZUH_REGISTRATION_SERVER=$Manager", 'WAZUH_AGENT_NAME=win11-soc')
  if ($p.ExitCode -ne 0) { throw "Falha ao instalar o agente Wazuh ($($p.ExitCode))" }
}
$conf = 'C:\Program Files (x86)\ossec-agent\ossec.conf'
if (-not (Select-String -Quiet -Path $conf -Pattern 'Microsoft-Windows-Sysmon/Operational')) {
  Add-Content -Path $conf -Encoding UTF8 -Value @"

<!-- SOC-Lab: canais extras -->
<ossec_config>
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
  <localfile>
    <location>Microsoft-Windows-Windows Defender/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
  <localfile>
    <location>Microsoft-Windows-PowerShell/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
</ossec_config>
"@
}
Restart-Service WazuhSvc
Start-Sleep 5
Write-Host ("Agente Wazuh: " + (Get-Service WazuhSvc).Status)
Stop-Transcript | Out-Null
exit 0
