# Caso 01: Força bruta em SSH no servidor Linux

**Data/hora da detecção:** 2026-12-16, 16:53 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Alta
**Classificação:** Verdadeiro positivo (com comprometimento confirmado)
**Status:** Escalado para o N2

## Cenário

O servidor Linux `ubuntu-soc` (10.10.10.30) tem SSH aberto com login por senha. Um atacante tenta adivinhar a senha do usuário `suporte` usando uma lista de senhas comuns.

## Simulação do ataque

Executado no próprio `ubuntu-soc` (10.10.10.30), que neste lab faz os dois papéis, atacante e alvo. Por isso o IP de origem é igual ao do servidor:

```bash
hydra -l suporte -P ~/lab/senhas.txt ssh://10.10.10.30 -t 4
```

**Resultado:** a senha foi descoberta.

```
[22][ssh] host: 10.10.10.30   login: suporte   password: suporte123
1 of 1 target successfully completed, 1 valid password found
```

O ataque começou 16:53:39 e terminou 16:53:49: cerca de 10 tentativas em 10 segundos.

![Saída do hydra](../img/01-hydra.png)

## Detecção no Wazuh

Busca usada no Threat Hunting: `agent.name:ubuntu-soc AND rule.groups:authentication_failed`

- **13 alertas de falha de autenticação** entre 16:53:41 e 16:53:49
- Regras disparadas:
  - **5760** sshd: authentication failed
  - **5503** PAM: User login failed
  - **2502** syslog: User missed the password more than one time (nível 10, agregação que sinaliza o padrão de força bruta)
- Logo em seguida, um alerta de **sucesso**: regra **5501** "PAM: Login session opened for user suporte", às 16:53:44–45

![Alertas no Wazuh](../img/01-alertas.png)

![Login com sucesso (regra 5501)](../img/01-sucesso.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 16:53:39 | Início do ataque de força bruta | hydra (atacante) |
| 16:53:41–49 | 13 falhas de autenticação SSH para o usuário `suporte` | Wazuh regras 5760 / 5503 / 2502 |
| 16:53:44–45 | **Login com sucesso** do usuário `suporte` | Wazuh regra 5501 |
| 16:53:49 | Fim do ataque | hydra (atacante) |

## Evidências

- **IP de origem (`data.srcip`):** 10.10.10.30
- **Usuário alvo (`data.dstuser`):** suporte
- **Volume:** 10 tentativas do hydra, que geraram 13 alertas de falha em ~8 segundos (o PAM e o sshd registram a mesma tentativa)
- **Houve login com sucesso?** Sim, senha `suporte123` descoberta e usada

## Mapeamento MITRE ATT&CK

- **Credential Access:** T1110.001 Brute Force: Password Guessing
- **Initial Access / Persistence:** T1078 Valid Accounts (o atacante passou a ter credencial válida)

## Análise

É um **verdadeiro positivo com comprometimento**. O padrão é inconfundível: várias falhas de login para a mesma conta, todas do mesmo IP, em poucos segundos. Nenhum usuário legítimo erra a senha tantas vezes nesse intervalo. O ponto crítico é que, logo após as falhas, há um **login bem-sucedido** da conta `suporte` (regra 5501) no mesmo horário e do mesmo IP: isso confirma que o atacante acertou a senha e entrou. Não é apenas tentativa, é invasão concretizada.

## Ações tomadas e recomendações

- **Contenção:** bloquear o IP de origem (firewall ou fail2ban) e encerrar sessões ativas do usuário `suporte`.
- **Recomendações:**
  - Trocar imediatamente a senha do usuário `suporte` por uma forte.
  - Investigar o que foi feito após o login (comandos, `sudo`, novos processos, persistência).
  - Desabilitar login SSH por senha e exigir chave; desabilitar acesso remoto de contas de serviço.
  - Avaliar limitar tentativas (fail2ban) e restringir o SSH a redes conhecidas.
- **Escalonamento:** escalado para o N2, por haver comprometimento confirmado.

## Lições aprendidas

- A regra de agregação (2502) é o atalho para enxergar o padrão de força bruta sem contar alerta por alerta.
- O que separa "tentativa" de "invasão" é verificar se existe um `authentication_success` logo depois, do mesmo IP. Sempre cruzar os dois.
