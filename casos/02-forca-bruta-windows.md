# Caso 02: Falhas de login no Windows pela rede

**Data/hora da detecção:** 2026-12-16, 17:38 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Média
**Classificação:** Verdadeiro positivo (sem comprometimento)
**Status:** Encerrado (não escalado)

## Cenário

A estação Windows `win11-soc` (10.10.10.20) expõe compartilhamento de arquivos (SMB) na rede interna. Um atacante na rede tenta adivinhar a senha da conta `analista` conectando-se repetidamente ao SMB.

## Simulação do ataque

Executado na máquina atacante (10.10.10.30):

```bash
for p in $(cat ~/lab/senhas.txt); do smbclient -L //10.10.10.20 -U "analista%$p" -m SMB3; done
```

**Resultado:** todas as tentativas falharam (`NT_STATUS_LOGON_FAILURE`), como esperado, porque a senha real do `analista` não estava na lista.

![Ataque SMB](../img/02-ataque.png)

## Detecção no Wazuh

Busca usada: `agent.name:win11-soc AND data.win.system.eventID:4625`

- **10 eventos 4625** (falha de logon) entre 17:38:28 e 17:38:47
- Regras disparadas:
  - **60122** Logon Failure - Unknown user or bad password (nível 5)
  - **60204** Multiple Windows Logon Failures (nível 10, agregação que sinaliza o padrão de força bruta)
- No JSON de cada evento: `logonType` = **3** (logon de rede) e `ipAddress` = **10.10.10.30**

![Alertas no Wazuh](../img/02-alertas.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 17:38:28–47 | 10 falhas de logon (Event ID 4625) para a conta `analista`, logon de rede | Wazuh regras 60122 / 60204 |
| (sem registro) | Nenhum logon com sucesso (4624) vindo de 10.10.10.30 | Wazuh |

## Evidências

- **Event ID:** 4625 (falha de logon)
- **Logon Type:** 3 (logon de rede, confirma que veio de outra máquina, não do console)
- **IP de origem (`data.win.eventdata.ipAddress`):** 10.10.10.30
- **Conta alvo (`data.win.eventdata.targetUserName`):** analista
- **Número de falhas:** 10 em ~19 segundos
- **Houve 4624 (sucesso) do mesmo IP depois?** **Não.** Os únicos logons com sucesso eram de 10.10.10.20 (acesso local legítimo).

## Mapeamento MITRE ATT&CK

- **Credential Access:** T1110 Brute Force

## Análise

É um **verdadeiro positivo sem comprometimento**. O ataque aconteceu de fato: 10 falhas em sequência, do mesmo IP, pela rede (logon type 3), contra a mesma conta. Mas, ao contrário do caso 01, **não existe nenhum 4624 (logon com sucesso) vindo do IP atacante** na janela do ataque. Os acessos bem-sucedidos no período eram esperados (origem local, 10.10.10.20). Ou seja: o atacante tentou e falhou, a conta não foi invadida. Por isso não é preciso escalar para o N2.

## Ações tomadas e recomendações

- **Contenção:** bloquear o IP de origem (10.10.10.30) no firewall.
- **Recomendações:**
  - Manter monitoramento sobre essa origem e sobre a conta `analista`.
  - Garantir política de bloqueio de conta (account lockout) após X falhas.
  - Restringir o acesso SMB a redes/hosts conhecidos.
  - Reavaliar se a estação precisa expor SMB na rede.
- **Escalonamento:** não necessário, pois não houve violação bem-sucedida.

## Lições aprendidas

- O mesmo padrão (muitas falhas, mesmo IP) pode terminar em dois vereditos diferentes. O que decide é sempre a mesma pergunta: **houve sucesso do IP atacante logo depois?** No caso 01, sim (comprometimento). No caso 02, não (tentativa frustrada).
- No Windows, o `logonType` conta a história: tipo 3 é rede (ataque remoto), tipo 2 seria console (alguém na máquina). Saber ler esse campo acelera a triagem.
