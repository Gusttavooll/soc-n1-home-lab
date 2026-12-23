# Caso 03: Criação de conta de administrador escondida

**Data/hora da detecção:** 2026-12-21, 20:05 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Alta
**Classificação:** Verdadeiro positivo (com comprometimento / persistência)
**Status:** Escalado para o N2

## Cenário

Após obter acesso à estação Windows `win11-soc`, o atacante cria uma nova conta local e a adiciona ao grupo de administradores, para manter acesso mesmo que a senha original seja trocada (persistência).

## Simulação da ação

Executado no Windows (PowerShell como administrador):

```powershell
net user suporte.ti Senha@123 /add
net localgroup Administradores suporte.ti /add
```

## Detecção no Wazuh

| Evento | Regra Wazuh | Nível | Descrição | Horário |
|---|---|---|---|---|
| 4720 | 60109 | 8 | User account enabled or created | 20:05:31 |
| 4732 | 60170 | 5 | Users Group Changed | 20:05:31 |
| 4732 | 60154 | 12 | **Administrators Group Changed** | 20:05:37 |
| Sysmon 1 | 92039 / 92031 | 3 | net.exe account discovery command / Discovery activity | 20:05:31–37 |

![Evento 4720](../img/03-4720.png)
![Evento 4732](../img/03-4732.png)
![Sysmon](../img/03-sysmon.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 20:05:31 | Conta `suporte.ti` criada (4720) | Wazuh regra 60109 |
| 20:05:37 | `suporte.ti` adicionada ao grupo **Administradores** (4732) | Wazuh regra 60154 |

Entre a criação e a elevação a administrador passaram **~6 segundos**: ritmo de automação/script, não de um admin trabalhando manualmente.

## Evidências

- **Conta criada (`targetUserName`):** suporte.ti
- **Máquina:** win11-soc
- **Grupo:** Administradores (nível 12, o mais crítico da série)
- **Quem executou (`subjectUserName`):** analista
- **Processo:** `net.exe`, visto pelo Sysmon
- **Processo pai (`parentImage`):** `powershell.exe` (a sessão de PowerShell elevada de onde os comandos saíram)

## Mapeamento MITRE ATT&CK

- **Persistence:** T1136.001 Create Account: Local Account
- **Persistence / Privilege Escalation:** T1098 Account Manipulation

## Análise

**Verdadeiro positivo.** Uma conta local nova foi criada e, 6 segundos depois, promovida a **administrador**. A janela de 6 segundos indica ação por script, não um admin configurando algo com calma. O nome `suporte.ti` imita um nome legítimo de TI, um disfarce típico. Numa triagem real, o N1 cruzaria isso com os chamados de mudança: se **não houver uma mudança autorizada** correspondente, o veredito é atividade maliciosa de persistência. Como é o caso aqui, o atacante garantiu uma porta de entrada que sobrevive à troca de senha da conta original.

## Ações tomadas e recomendações

- **Contenção:** desativar/remover a conta `suporte.ti` (`net user suporte.ti /active:no` e depois remoção), encerrar sessões dela e isolar a máquina se necessário.
- **Recomendações:**
  - Investigar como o atacante obteve privilégio para rodar `net.exe` (o 4688/Sysmon mostra o processo pai e a origem).
  - Procurar outras contas criadas e outras formas de persistência (tarefas agendadas, serviços, chaves Run).
  - Rever quem tem direito de alterar o grupo Administradores.
- **Escalonamento:** escalado para o N2, por ser persistência com privilégio de administrador.

## Lições aprendidas

- A regra de nível **12** (Administrators Group Changed) é um dos alertas mais importantes do Windows: mudança no grupo de administradores quase sempre merece olhar imediato.
- **Processo pai** é a resposta à pergunta "quem abriu esse programa?". O `net.exe` sozinho não diz muito; saber que ele foi chamado por `powershell.exe` (neste lab) ou, num ataque real, por algo como `winword.exe` (uma macro) ou um processo estranho, é o que revela a cadeia do ataque. Por isso o Sysmon (que registra processo pai) complementa os logs nativos do Windows.
- O intervalo curto entre eventos (criar + promover em segundos) é, por si só, um indicador de automação.
