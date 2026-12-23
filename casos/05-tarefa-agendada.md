# Caso 05: Persistência com tarefa agendada

**Data/hora da detecção:** 2026-12-21, 20:56 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Alta
**Classificação:** Verdadeiro positivo (persistência)
**Status:** Escalado para o N2

## Cenário

Para manter acesso, o atacante cria uma **tarefa agendada** com nome que parece legítimo, configurada para rodar automaticamente a cada logon. Assim ele reexecuta seu código mesmo depois de reinicializações.

## Simulação da ação

Executado no Windows (PowerShell como administrador):

```powershell
schtasks /create /tn "AtualizadorChrome" /tr "powershell.exe -w hidden -c Start-Process calc" /sc onlogon /ru analista
```

Saída: `ÊXITO: a tarefa agendada "AtualizadorChrome" foi criada corretamente.`

![Criação da tarefa](../img/05-acao.png)

## Detecção no Wazuh

- Regra **60228**, nível **4**, "A scheduled task was created" (Event ID **4698**), às 20:56.

![Alertas no Wazuh](../img/05-alertas.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 20:56 | Tarefa agendada `AtualizadorChrome` criada | Wazuh regra 60228 (4698) |

## Evidências

- **Nome da tarefa:** `AtualizadorChrome` (imita um atualizador do Chrome)
- **O que executa (`tr`):** `powershell.exe -w hidden -c Start-Process calc` (neste lab abre a calculadora; `-w hidden` = janela escondida)
- **Gatilho (`sc`):** `onlogon` (dispara a cada logon do usuário)
- **Executa como (`ru`):** analista
- **Quem criou:** analista
- **Processo:** `schtasks.exe`, chamado por `powershell.exe`

## Mapeamento MITRE ATT&CK

- **Persistence / Execution:** T1053.005 Scheduled Task/Job: Scheduled Task

## Análise

**Verdadeiro positivo de persistência.** Três sinais, juntos, apontam para abuso e não para uma tarefa legítima:
1. **Nome disfarçado** (`AtualizadorChrome`) para se misturar às tarefas normais do sistema.
2. **Execução escondida** (`-w hidden`), sem janela visível para o usuário.
3. **Gatilho `onlogon`**, que garante reexecução automática a cada login, mesmo após reinicializar.

Como no caso 3, numa triagem real o analista cruzaria com chamados de mudança: sem uma tarefa autorizada equivalente, isto é persistência maliciosa. O payload aqui é inofensivo (calc), mas a estrutura é a de um mecanismo de persistência real, onde o `Start-Process calc` seria trocado por um malware.

## Ações tomadas e recomendações

- **Contenção:** remover a tarefa (`schtasks /delete /tn "AtualizadorChrome" /f`) e isolar a máquina se houver outros indícios.
- **Recomendações:**
  - Procurar outras tarefas agendadas suspeitas e outras formas de persistência (serviços, chaves Run, contas novas).
  - Investigar o que a tarefa executaria de fato e como o atacante obteve privilégio.
  - Monitorar criações de tarefa (4698) com nomes que imitam software conhecido.
- **Escalonamento:** escalado para o N2, por ser persistência.

## Lições aprendidas

- O campo `tr` (a ação) e o `sc` (o gatilho) são o coração da análise de uma tarefa agendada: dizem **o que** roda e **quando**.
- `-w hidden` e gatilhos automáticos (`onlogon`, `onstart`) são sinais fortes de abuso.
- Reaparece o reflexo do caso 3: "existe mudança autorizada para isto?". Sem chamado, é malicioso.
