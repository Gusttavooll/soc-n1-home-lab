# Caso 04: PowerShell codificado

**Data/hora da detecção:** 2026-12-21, entre 20:40 e 20:49 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Média
**Classificação:** Verdadeiro positivo (atividade suspeita / ofuscação)
**Status:** Investigar origem; escalar se houver contexto de ataque

## Cenário

O atacante executa um comando PowerShell "codificado" (Base64, parâmetro `-EncodedCommand`) para esconder o que está fazendo de quem só olha a linha de comando de relance.

## Simulação da ação

Executado no Windows:

```powershell
powershell -NoProfile -EncodedCommand dwBoAG8AYQBtAGkAOwAgAGgAbwBzAHQAbgBhAG0AZQA=
```

## Detecção no Wazuh

- Regra **92057**, nível **12**, mapeada em **T1059.001** (PowerShell), disparada a partir do Sysmon Event ID 1.
- A linha de comando (`data.win.eventdata.commandLine`) continha `-EncodedCommand` seguido do Base64.

## Decodificação (CyberChef)

Receita: **From Base64** → **Decode text (UTF-16LE)**. Resultado:

```
whoami; hostname
```

![Decodificação no CyberChef](../img/04-cyberchef.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 20:40–20:49 | Execução de PowerShell com `-EncodedCommand` | Sysmon (Wazuh regra 92057) |

## Evidências

- **Processo:** powershell.exe
- **Linha de comando:** continha `-EncodedCommand <base64>`
- **Processo pai (`parentImage`):** `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` (um PowerShell abriu outro PowerShell)
- **Comando decodificado:** `whoami; hostname`

## Mapeamento MITRE ATT&CK

- **Execution:** T1059.001 Command and Scripting Interpreter: PowerShell
- **Stealth:** T1027 Obfuscated Files or Information (até o ATT&CK v18, essa tática se chamava Defense Evasion)

## Análise

O comando em si (`whoami; hostname`) é de **reconhecimento** e, isolado, tem baixo poder de dano: só revela o usuário atual e o nome da máquina. **O que realmente chama atenção é a ofuscação**: não há motivo legítimo para esconder um comando tão simples em Base64. Esse disfarce é a marca de um atacante tentando passar despercebido pela monitoração. Por isso o caso é tratado como **verdadeiro positivo** de atividade suspeita: o veredito final depende do contexto (de onde partiu, qual o processo pai de verdade, se houve mais comandos ofuscados em seguida). Num ataque real, `whoami`/`hostname` costumam ser os **primeiros passos** da fase de reconhecimento, logo após a invasão.

## Ações tomadas e recomendações

- **Contenção:** nenhuma ação destrutiva necessária para este comando; priorizar a investigação.
- **Recomendações:**
  - Investigar quem/o quê disparou o PowerShell e procurar outros comandos ofuscados na mesma sessão.
  - Confirmar que o **PowerShell Script Block Logging** está ativo (ele registra o conteúdo já decodificado).
  - Criar/validar regra de alerta para qualquer uso de `-EncodedCommand` / `-enc`.
- **Escalonamento:** escalar se houver sinais de que faz parte de uma cadeia de ataque maior.

## Lições aprendidas

- A pergunta certa aqui não é só "o comando é perigoso?", mas **"por que alguém esconderia isto?"**. Ofuscação, por si só, é um indicador.
- `-EncodedCommand` (ou `-enc`) na linha de comando é um gatilho clássico de caça a ameaças. Vale ter uma regra que alerte sempre que aparecer.
- `whoami` e `hostname` logo após um acesso quase sempre indicam a fase de **reconhecimento** de um atacante.
