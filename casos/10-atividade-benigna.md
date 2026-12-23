# Caso 10: Atividade benigna (usuário errou a senha)

**Data/hora da detecção:** 2026-12-22, 21:05 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Baixa
**Classificação:** Benigno (verdadeiro positivo benigno)
**Status:** Encerrado (não escalado)

## Cenário

Um usuário legítimo erra a senha ao acessar o servidor por SSH e acerta na terceira tentativa. O alerta dispara, e o analista precisa decidir se é ataque ou uso normal. É o oposto do caso 1: mesmo tipo de evento, veredito diferente.

## Simulação da ação

No PC, conexão SSH ao `ubuntu-soc`, errando a senha duas vezes e acertando na terceira:

```bash
ssh -p 2222 analista@localhost
# Permission denied (1ª e 2ª tentativa), sucesso na 3ª
```

A própria mensagem de boas-vindas do Ubuntu mostra: `Last login: ... from 10.10.10.1`.

![Ação no terminal](../img/10-acao.png)

## Detecção no Wazuh

Busca: `agent.name:ubuntu-soc` (período curto)

| Evento | Regra | Nível | Descrição | Horário |
|---|---|---|---|---|
| falha | 5760 | 5 | sshd: authentication failed | 21:05:11 |
| falha | 5760 | 5 | sshd: authentication failed | 21:05:15 |
| falha (PAM) | 5503 | 5 | PAM: User login failed | 21:05:09 |
| sucesso | 5715 | 3 | sshd: authentication success | 21:05:35 |
| sessão | 5501 | 3 | PAM: Login session opened | 21:05:35 |

![Alertas no Wazuh](../img/10-alertas.png)

Detalhes dos alertas, com usuário `analista` e, nos registros do sshd, origem `10.10.10.1`:

![1ª falha (regra 5760)](../img/10-detalhe-1.png)
![2ª falha (regra 5760)](../img/10-detalhe-2.png)
![Sessão aberta (regra 5501)](../img/10-detalhe-3.png)
![Login aceito (regra 5715)](../img/10-detalhe-4.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 21:05:09–15 | 2 falhas de autenticação do usuário `analista` | Wazuh regras 5760/5503 |
| 21:05:35 | Login com sucesso do mesmo usuário | Wazuh regras 5715/5501 |

Tudo em cerca de **25 segundos**, origem **10.10.10.1** (o próprio PC via redirecionamento de porta).

> **Diferença de relógio:** o log original do Ubuntu marca a primeira falha às 00:11:14 UTC (21:11:14 no horário local), e o alerta do Wazuh marca 21:05:11. São cerca de 6 minutos de diferença entre as duas VMs. Os horários acima são os do Wazuh. Num SOC real, todas as máquinas precisam de NTP, senão a linha do tempo entre fontes diferentes fica errada.

## Evidências

- **Nº de falhas:** 2 (+ o registro PAM)
- **Nº de sucessos:** 1
- **Usuário:** `analista` (conta legítima)
- **Origem:** 10.10.10.1 (conhecida)

## Por que NÃO é força bruta

Comparando com o caso 1 (força bruta com hydra):

| | Caso 1 (ataque) | Caso 10 (benigno) |
|---|---|---|
| Nº de tentativas | 10 em segundos (13 alertas) | 2 |
| Usuário | `suporte` (alvo) | `analista` (legítimo) |
| Origem | atacante | o próprio PC, conhecido |
| Padrão | automação | humano errando a senha |

Poucas tentativas, usuário legítimo, origem conhecida e ritmo humano: é alguém que simplesmente errou a senha.

## Classificação: benigno (verdadeiro positivo benigno)

Ponto de vocabulário que vale em entrevista:
- **Falso positivo** = o alerta está **errado**, aponta algo que **não** aconteceu.
- Aqui o alerta está **certo**: as falhas de login **aconteceram mesmo**, só que a atividade é **inofensiva**. O termo preciso é **benigno** (ou "verdadeiro positivo benigno").

Na prática, encerra-se o caso do mesmo jeito; usar o termo correto mostra maturidade.

## Mapeamento MITRE ATT&CK

- Não se aplica: não há atividade maliciosa.

## Ações tomadas e recomendações

- **Contenção:** nenhuma; atividade legítima.
- **Recomendações:** nenhuma ação necessária. Se esse tipo de alerta for muito frequente para usuários legítimos, considerar ajustar limiares/regras para reduzir ruído.
- **Escalonamento:** não.

## Lições aprendidas

- O **mesmo tipo de evento** (falhas + sucesso) pode ser ataque (caso 1) ou uso normal (caso 10). O que decide é o **contexto**: quantidade, ritmo, usuário e origem.
- Diferenciar **falso positivo** (alerta errado) de **benigno** (alerta certo, atividade inofensiva) é vocabulário de analista maduro.
- Saber **fechar rápido** o que é inofensivo é tão importante quanto achar o que é perigoso: é o que mantém a fila de alertas sob controle no dia a dia do SOC.
