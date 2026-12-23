# SOC N1 Home Lab: Wazuh + Windows 11 + Ubuntu

Laboratório pessoal para praticar o trabalho de um **analista de SOC nível 1**: coleta de logs, triagem de alertas, classificação (verdadeiro ou falso positivo), mapeamento no **MITRE ATT&CK** e documentação de incidentes.

**Resumo:** 10 casos documentados, 3 VMs, 7 verdadeiros positivos, 1 atividade benigna, 1 lacuna de visibilidade e 1 priorização de vulnerabilidades.

**Navegação:** [Arquitetura](#arquitetura) · [Casos](#casos-investigados) · [Passo a passo](#passo-a-passo-dos-casos) · [Glossário](glossario.md) · [Caderno de consulta](caderno-de-consulta.md) · [Como reproduzir](#como-reproduzir)

Os ataques são simulados por mim, dentro de uma rede isolada no VirtualBox. Depois eu investigo cada alerta como se estivesse no turno de um SOC.

## Arquitetura

```
                 Rede NAT isolada "SOC-LAB" (10.10.10.0/24)
 ┌──────────────────┐   ┌──────────────────────┐   ┌───────────────────────┐
 │ SOC-Wazuh        │   │ SOC-Win11            │   │ SOC-Ubuntu            │
 │ 10.10.10.10      │◄──┤ 10.10.10.20          │   │ 10.10.10.30           │
 │ Wazuh 4.14       │   │ Windows 11 Ent. LTSC │   │ Ubuntu Server 24.04   │
 │ (SIEM / XDR)     │◄──┤ Sysmon + agente      │   │ agente Wazuh          │
 │                  │   │ Wazuh                │──►│ hydra, nmap (atacante)│
 └──────────────────┘   └──────────────────────┘   └───────────────────────┘
          ▲                         logs dos agentes (1514/tcp)
          └──────────────────────────────────────────────────────┘
```

| Máquina | Papel | Fontes de log coletadas |
|---|---|---|
| SOC-Wazuh | SIEM: correlação, alertas, painel, detecção de vulnerabilidades | — |
| SOC-Win11 | Estação de trabalho do "funcionário" | Windows Security, Sysmon, Windows Defender, PowerShell |
| SOC-Ubuntu | Servidor Linux e máquina de ataque | auth.log (SSH/sudo), syslog, integridade de arquivos (FIM) |

![Agentes ativos no Wazuh](img/00-agentes.png)

## O que o lab tem

- Instalação **automatizada** das 3 VMs com PowerShell e `VBoxManage` (modo headless), em [`scripts/`](scripts/)
- **Sysmon** com a configuração da comunidade SwiftOnSecurity
- **Políticas de auditoria** do Windows: logon, bloqueio de conta, criação de contas e grupos, criação de processos com linha de comando, tarefas agendadas
- **PowerShell Script Block Logging**
- **Monitoramento de integridade** em tempo real de uma pasta "sensível" no Linux
- Script para **remover o lab inteiro** com segurança

## Casos investigados

| # | Caso | Técnica MITRE | Classificação | Relatório |
|---|---|---|---|---|
| 01 | Força bruta em SSH | T1110.001, T1078 | ✅ Verdadeiro positivo | [casos/01-forca-bruta-ssh.md](casos/01-forca-bruta-ssh.md) |
| 02 | Falhas de login no Windows pela rede | T1110 | ✅ Verdadeiro positivo | [casos/02-forca-bruta-windows.md](casos/02-forca-bruta-windows.md) |
| 03 | Conta nova adicionada aos administradores | T1136.001, T1098 | ✅ Verdadeiro positivo | [casos/03-conta-admin-escondida.md](casos/03-conta-admin-escondida.md) |
| 04 | PowerShell codificado | T1059.001, T1027 | ✅ Verdadeiro positivo | [casos/04-powershell-codificado.md](casos/04-powershell-codificado.md) |
| 05 | Persistência com tarefa agendada | T1053.005 | ✅ Verdadeiro positivo | [casos/05-tarefa-agendada.md](casos/05-tarefa-agendada.md) |
| 06 | Malware detectado pelo antivírus (EICAR) | — | ✅ Verdadeiro positivo | [casos/06-malware-eicar.md](casos/06-malware-eicar.md) |
| 07 | Alteração de arquivo sensível (FIM) | T1565.001 | ✅ Verdadeiro positivo | [casos/07-integridade-arquivo.md](casos/07-integridade-arquivo.md) |
| 08 | Lacuna de visibilidade: varredura de portas | T1046 | ⚠️ Lacuna identificada | [casos/08-lacuna-visibilidade.md](casos/08-lacuna-visibilidade.md) |
| 09 | Priorização de vulnerabilidades | — | ✅ Top 5 priorizado | [casos/09-priorizacao-vulnerabilidades.md](casos/09-priorizacao-vulnerabilidades.md) |
| 10 | Benigno: usuário errou a senha | — | ✅ Benigno (VP benigno) | [casos/10-atividade-benigna.md](casos/10-atividade-benigna.md) |

## Passo a passo dos casos

Resumo de cada investigação. O relatório completo tem todos os prints, a linha do tempo, as evidências e as recomendações.

### 01 · Força bruta em SSH

1. Rodei o hydra com uma lista de senhas contra a conta `suporte`.
2. Filtrei as falhas de autenticação no Wazuh: 13 alertas em cerca de 8 segundos.
3. Procurei um login com sucesso logo depois e encontrei (regra 5501).

**Veredito:** verdadeiro positivo com comprometimento. Escalado para o N2. [Ler o relatório](casos/01-forca-bruta-ssh.md)

<details>
<summary>Ver print</summary>

![01 · Força bruta em SSH](img/01-alertas.png)

</details>

### 02 · Falhas de login no Windows

1. Testei a mesma lista de senhas no SMB da estação Windows.
2. Filtrei o evento 4625: 10 falhas do mesmo IP, com logon tipo 3 (rede).
3. Conferi se houve um 4624 vindo do mesmo IP. Não houve.

**Veredito:** verdadeiro positivo sem comprometimento. Encerrado. [Ler o relatório](casos/02-forca-bruta-windows.md)

<details>
<summary>Ver print</summary>

![02 · Falhas de login no Windows](img/02-alertas.png)

</details>

### 03 · Conta nova nos administradores

1. Criei a conta `suporte.ti` e a coloquei no grupo Administradores.
2. Encontrei os eventos 4720 e 4732, com 6 segundos entre eles.
3. Usei o Sysmon para ver o processo e o processo pai.

**Veredito:** verdadeiro positivo, persistência. Escalado para o N2. [Ler o relatório](casos/03-conta-admin-escondida.md)

<details>
<summary>Ver print</summary>

![03 · Conta nova nos administradores](img/03-4732.png)

</details>

### 04 · PowerShell codificado

1. Executei um comando com `-EncodedCommand`.
2. Localizei o alerta de nível 12 (regra 92057).
3. Decodifiquei o Base64 no CyberChef: `whoami; hostname`.

**Veredito:** verdadeiro positivo, ofuscação. Investigar a origem. [Ler o relatório](casos/04-powershell-codificado.md)

<details>
<summary>Ver print</summary>

![04 · PowerShell codificado](img/04-cyberchef.png)

</details>

### 05 · Persistência com tarefa agendada

1. Criei a tarefa `AtualizadorChrome`, que roda a cada logon.
2. Filtrei o evento 4698.
3. Analisei a ação, o gatilho e o nome disfarçado.

**Veredito:** verdadeiro positivo, persistência. Escalado para o N2. [Ler o relatório](casos/05-tarefa-agendada.md)

<details>
<summary>Ver print</summary>

![05 · Persistência com tarefa agendada](img/05-alertas.png)

</details>

### 06 · Malware detectado pelo antivírus

1. Gravei o arquivo de teste EICAR com o nome `fatura.txt`.
2. Confirmei a detecção (1116) e a ação do Defender (1117).
3. Listei o que falta verificar: origem e alcance.

**Veredito:** verdadeiro positivo, contido pelo antivírus. [Ler o relatório](casos/06-malware-eicar.md)

<details>
<summary>Ver print</summary>

![06 · Malware detectado pelo antivírus](img/06-1116.png)

</details>

### 07 · Alteração de arquivo sensível

1. Alterei a planilha de salários fictícia no Linux.
2. Vi as duas mudanças no monitoramento de integridade (regra 550).
3. Registrei que o "quem" depende de cruzar com os logs de `sudo`.

**Veredito:** verdadeiro positivo. Escalado para o N2. [Ler o relatório](casos/07-integridade-arquivo.md)

<details>
<summary>Ver print</summary>

![07 · Alteração de arquivo sensível](img/07-alertas.png)

</details>

### 08 · O que o SIEM não vê

1. Fiz uma varredura de portas com o nmap: 135, 139 e 445 abertas.
2. Procurei alertas da varredura nas duas máquinas e não encontrei.
3. Recomendei IDS de rede e logs de firewall.

**Veredito:** lacuna de visibilidade. [Ler o relatório](casos/08-lacuna-visibilidade.md)

<details>
<summary>Ver print</summary>

![08 · O que o SIEM não vê](img/08-acao.png)

</details>

### 09 · Priorização de vulnerabilidades

1. Levantei as vulnerabilidades das duas VMs: 63 críticas e 1.099 altas.
2. Comparei nota, execução remota, exposição e correção disponível.
3. Montei um top 5 com a ordem de correção.

**Veredito:** uma atualização do Windows corrige as 4 primeiras. [Ler o relatório](casos/09-priorizacao-vulnerabilidades.md)

<details>
<summary>Ver print</summary>

![09 · Priorização de vulnerabilidades](img/09-overview.png)

</details>

### 10 · Usuário errou a senha

1. Errei a senha do SSH duas vezes e acertei na terceira.
2. Comparei com o caso 01: quantidade, ritmo, usuário e origem.

**Veredito:** benigno. Encerrado. [Ler o relatório](casos/10-atividade-benigna.md)

<details>
<summary>Ver print</summary>

![10 · Usuário errou a senha](img/10-alertas.png)

</details>

## Vocabulário essencial

| Termo | Em uma frase |
|---|---|
| **Verdadeiro positivo (TP)** | O alerta está certo e a atividade é maliciosa. |
| **Falso positivo (FP)** | O alerta está errado: aponta algo que não aconteceu. |
| **Benigno** | O alerta está certo, mas a atividade é inofensiva. |
| **Escalar** | Passar o caso ao N2 com as evidências. |
| **Conter** | Limitar o dano: bloquear IP, desativar conta, isolar máquina. |
| **MITRE ATT&CK** | Base pública de táticas e técnicas de ataque. |
| **SIEM** | Plataforma que reúne logs e gera alertas (aqui, o Wazuh). |

A lista completa, com os IDs de evento do Windows, está no [glossário](glossario.md).

## Caderno de consulta

Todas as buscas (DQL) usadas nos exercícios, organizadas por tipo de caso, em [caderno-de-consulta.md](caderno-de-consulta.md).

## Fluxo de investigação que eu sigo

1. **Detectar:** alerta no Wazuh
2. **Triar:** quem, o quê, quando, de onde, em qual máquina
3. **Classificar:** verdadeiro positivo, falso positivo ou benigno
4. **Mapear:** tática e técnica no MITRE ATT&CK
5. **Responder:** conter, escalar para o N2 ou encerrar
6. **Documentar:** relatório com linha do tempo, evidências e recomendações

## Ferramentas

Wazuh · Sysmon · Windows Event Logs · VirtualBox · PowerShell · Bash · Hydra · Nmap · MITRE ATT&CK · CyberChef

## Como reproduzir

Requisitos: Windows com VirtualBox 7 ou mais novo e pelo menos 80 GB livres em disco.

```powershell
# cria as 3 VMs (rode a partir da pasta do repositório)
powershell -ExecutionPolicy Bypass -File .\scripts\criar-lab.ps1

# remove o lab, incluindo as VMs e a pasta D:\SOC-Lab
powershell -ExecutionPolicy Bypass -File .\scripts\remover-lab.ps1
```

Por padrão, tudo é instalado em `D:\SOC-Lab`. Use `-LabRoot` para criar em outra pasta e `-LabPassword` para trocar a senha das VMs. O painel do Wazuh fica em `https://localhost:8443`.

## Aviso

Todas as senhas que aparecem neste repositório são de um **laboratório isolado** e não são usadas em nenhum outro lugar. Os ataques foram feitos apenas contra máquinas minhas.
