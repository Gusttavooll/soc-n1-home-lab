# Caderno de consulta: buscas do Wazuh (SOC N1)

Cola rápida com as buscas (DQL) usadas nos exercícios, organizadas por tipo de caso. Não precisa decorar: a ideia é consultar. No dia a dia, você também usa os **filtros clicáveis** da própria tela e a documentação do Wazuh.

> Onde usar: menu **☰ → Threat Hunting → Events** (ou **File Integrity Monitoring** e **Vulnerability Detection** quando indicado). Ajuste o **período** (canto superior direito) para o horário do evento.

## Filtros que servem para tudo

| Objetivo | Busca |
|---|---|
| Só a estação Windows | `agent.name:win11-soc` |
| Só o servidor Linux | `agent.name:ubuntu-soc` |
| Combinar condições | use `AND` entre elas |
| Por ID de evento do Windows | `data.win.system.eventID:<número>` |
| Por grupo de regra | `rule.groups:<grupo>` |

## Caso 1 e 2: força bruta / tentativas de login

| O que procurar | Busca |
|---|---|
| Falhas de login no Linux (SSH) | `agent.name:ubuntu-soc AND rule.groups:authentication_failed` |
| Login com sucesso no Linux | `agent.name:ubuntu-soc AND rule.groups:authentication_success` |
| Falhas de logon no Windows | `agent.name:win11-soc AND data.win.system.eventID:4625` |
| Logon com sucesso no Windows | `agent.name:win11-soc AND data.win.system.eventID:4624` |

**Campos-chave no JSON:** `data.srcip` (IP de origem no Linux), `data.win.eventdata.ipAddress` (IP no Windows), `data.win.eventdata.logonType` (3 = rede).
**A pergunta que decide o veredito:** houve **sucesso** do mesmo IP logo depois das falhas? Sim → comprometimento.

## Caso 3: conta/admin criada

| O que procurar | Busca |
|---|---|
| Conta de usuário criada | `agent.name:win11-soc AND data.win.system.eventID:4720` |
| Membro adicionado a grupo | `agent.name:win11-soc AND data.win.system.eventID:4732` |
| O comando no Sysmon | `agent.name:win11-soc AND data.win.system.eventID:1 AND data.win.eventdata.commandLine:*<nome_da_conta>*` |

**Campos-chave:** `data.win.eventdata.targetUserName` (conta criada), `subjectUserName` (quem fez), `parentImage` (processo pai).

## Caso 4: PowerShell codificado

| O que procurar | Busca |
|---|---|
| PowerShell com `-EncodedCommand` | `agent.name:win11-soc AND data.win.system.eventID:1 AND data.win.eventdata.commandLine:*EncodedCommand*` |
| Variante `-enc` | `agent.name:win11-soc AND data.win.eventdata.commandLine:*-enc*` |

**Para decodificar:** CyberChef → `From Base64` → `Decode text (UTF-16LE)`.

## Caso 5: persistência por tarefa agendada

| O que procurar | Busca |
|---|---|
| Tarefa agendada criada | `agent.name:win11-soc AND data.win.system.eventID:4698` |

**Campos-chave:** o que a tarefa executa (ação, `tr`) e o gatilho (`sc`, ex. `onlogon`).
**Observação (lição do ex. 8):** a tela de Events mostra só o que **vira alerta**. Processos comuns sem regra (ex. `schtasks.exe` puro) podem não aparecer.

## Caso 6: malware detectado pelo antivírus

| O que procurar | Busca |
|---|---|
| Defender **detectou** | `agent.name:win11-soc AND data.win.system.eventID:1116` |
| Defender **agiu** (remediou) | `agent.name:win11-soc AND data.win.system.eventID:1117` |
| Qualquer evento do Defender | `agent.name:win11-soc AND rule.groups:windows_defender` |

**Regra:** 1116 sem 1117 = detectou mas **não** conteve (ação manual). Pergunta do N1: **de onde veio e está em mais algum lugar?**

## Caso 7: integridade de arquivos (FIM)

| O que procurar | Busca |
|---|---|
| Alterações monitoradas pelo FIM | `rule.groups:syscheck` |
| Alterações numa pasta específica | `rule.groups:syscheck AND syscheck.path:*/srv/financeiro/*` |

(também pelo menu **File Integrity Monitoring → Events**)
**Lição:** o FIM diz **o quê** e **quando** mudou, mas não **quem**. Para o "quem", cruze com os logs de `sudo`/autenticação pelo horário.

## Caso 8: lacuna de visibilidade (varredura de portas)

Não há busca: uma varredura de rede (nmap) **não gera alerta** porque não há fonte de log de rede. Lição: "sem alerta" pode significar "sem a fonte certa". Cobertura futura: **Suricata (IDS)**, **logs de firewall**, regra para muitos destinos/portas de um mesmo IP.

## Caso 9: vulnerabilidades (CVEs)

| O que procurar | Busca |
|---|---|
| Só as críticas | `vulnerability.severity:Critical` |
| Críticas no Linux | `vulnerability.severity:Critical AND agent.name:ubuntu-soc` |
| Críticas no Windows | `vulnerability.severity:Critical AND agent.name:win11-soc` |

(menu **Vulnerability Detection → Inventory**)
**Campos-chave:** `vulnerability.id` (a CVE), `package.name`, `score.base` (nota), `scanner.condition` (versão corrigida = tem patch).
**Priorização:** nota alta + execução remota (RCE) + exposto na rede + tem correção = topo da fila.

## Operadores úteis do DQL

| Para | Escreva |
|---|---|
| E / OU / NÃO | `AND` / `OR` / `NOT` |
| Curinga (qualquer texto) | `*` (ex.: `*calc*`) |
| Valor exato com espaços | use aspas: `"Administrators Group Changed"` |
| Intervalo de tempo | seletor no canto superior direito (Today, Last 1 hour, Last 15 minutes) |
