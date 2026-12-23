# Caso 09: Priorização de vulnerabilidades (CVEs)

**Data:** 2026-12-22
**Analista:** Gustavo
**Tipo:** Exercício de triagem de vulnerabilidades (Vulnerability Detection do Wazuh)

## Cenário

O Wazuh encontrou **milhares** de vulnerabilidades nas duas VMs (1.159 no Windows, 1.085 no Ubuntu; 63 críticas, 1.099 altas). Nenhum time corrige tudo de uma vez. O trabalho do analista é **priorizar**: decidir o que atacar primeiro.

![Visão geral de vulnerabilidades](../img/09-overview.png)

## Como priorizar (o que decide a ordem)

Não basta olhar a nota (CVSS score). O que coloca uma falha no topo da fila é a combinação de:
1. **Severidade alta** (score próximo de 9.8–10)
2. **Execução remota de código (RCE)** sem autenticação — atacável pela rede, sem login
3. **Exposição** do serviço na rede
4. **Existência de correção** (quanto mais fácil corrigir, mais rápido se fecha o risco)

## Top 5 priorizado

![Tabela de priorização](../img/09-priorizacao.png)

| # | CVE | Máquina e pacote | Severidade | Tem correção? | Por que priorizei |
|---|---|---|---|---|---|
| 1 | CVE-2026-97805 | Windows 11 (driver de partições) | Crítica, 9.8 | Sim, atualizar para a build 10.0.26100.9711 | Execução remota de código pela rede, sem login |
| 2 | CVE-2026-96924 | Windows 11 (OLE) | Crítica, 9.8 | Sim, mesma atualização | Execução remota de código pela rede, sem login |
| 3 | CVE-2026-96909 | Windows 11 (BitLocker) | Crítica, 9.8 | Sim, mesma atualização | Execução remota de código pela rede, sem login |
| 4 | CVE-2026-85928 | Windows 11 (Volume Manager) | Crítica, 9.8 | Sim, mesma atualização | Execução remota de código pela rede, sem login |
| 5 | CVE-2024-32659 | Ubuntu (libfreerdp2) | Crítica, 9.8 | Sim, pelo Ubuntu Pro (ESM) | Crítica no papel, mas só afeta quem usa o **cliente** RDP para se conectar a um servidor malicioso; não é atacável de fora |

![CVE-2026-97805](../img/09-cve-97805.png)
![CVE-2026-96924](../img/09-cve-96924.png)
![CVE-2026-96909](../img/09-cve-96909.png)
![CVE-2026-85928](../img/09-cve-85928.png)
![CVE-2024-32659, libfreerdp2 (Ubuntu)](../img/09-ubuntu-freerdp-1.png)
![CVE-2024-32658, outra falha do mesmo pacote](../img/09-ubuntu-freerdp-2.png)

## Recomendação final

**Aplicar primeiro a atualização cumulativa do Windows** (para a build 10.0.26100.9711 ou mais nova): uma única atualização fecha as **4 RCEs críticas** do Windows de uma vez. A falha do Ubuntu (libfreerdp2) entra no **ciclo normal de atualização**, com prioridade menor, porque afeta apenas o cliente RDP (exige que o usuário se conecte a um servidor malicioso) e a correção vem pelo Ubuntu Pro (ESM).

## Mapeamento MITRE ATT&CK

- Não se aplica diretamente (é gestão de vulnerabilidades, não um ataque). As falhas de RCE habilitariam técnicas de **Initial Access** / **Execution** se exploradas.

## Lições aprendidas

- **Nota alta não é o mesmo que prioridade máxima.** As quatro do Windows e a do Ubuntu têm todas 9.8, mas o contexto muda tudo: as do Windows são atacáveis pela rede sem login; a do Ubuntu só afeta quem usa o cliente RDP. O **contexto de exploração** decide a ordem.
- Falhas repetem o mesmo pacote em muitas linhas (o kernel do Linux sozinho soma mais de mil). Por isso o número total assusta, mas **uma correção fecha muitas de uma vez**.
- A melhor recomendação é a mais acionável: "uma atualização do Windows fecha 4 RCEs críticas" é mais útil para o time do que uma lista solta de CVEs.
- No dia a dia, não se decora a sintaxe das buscas: usa-se os filtros clicáveis da tela, a documentação do Wazuh e os playbooks da equipe.
