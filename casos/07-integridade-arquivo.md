# Caso 07: Alteração de arquivo sensível (File Integrity Monitoring)

**Data/hora da detecção:** 2026-12-22, 19:40 (horário da máquina)
**Analista:** Gustavo
**Severidade:** Alta (dado sensível: folha de salários)
**Classificação:** Verdadeiro positivo (alteração não autorizada)
**Status:** Escalado para o N2

## Cenário

O servidor `ubuntu-soc` tem a pasta `/srv/financeiro` monitorada em tempo real pelo FIM (File Integrity Monitoring) do Wazuh. Uma alteração no arquivo de salários dispara alerta.

## Simulação da ação

Executado no Ubuntu (duas vezes):

```bash
sudo bash -c 'echo "joao;99999" >> /srv/financeiro/salarios.csv'
```

![Alteração do arquivo](../img/07-acao.png)

## Detecção no Wazuh

Menu **File Integrity Monitoring → Events** (ou busca `rule.groups:syscheck`).

| Evento | Regra | Nível | Descrição | Caminho | Horário |
|---|---|---|---|---|---|
| modified | 550 | 7 | Integrity checksum changed | /srv/financeiro/salarios.csv | 19:40:21 |
| modified | 550 | 7 | Integrity checksum changed | /srv/financeiro/salarios.csv | 19:40:42 |

(duas alterações, porque o comando foi rodado duas vezes)

![Alertas FIM no Wazuh](../img/07-alertas.png)

## Linha do tempo

| Horário | Evento | Fonte |
|---|---|---|
| 19:40:21 | Arquivo salarios.csv modificado (1ª vez) | Wazuh regra 550 (syscheck) |
| 19:40:42 | Arquivo salarios.csv modificado (2ª vez) | Wazuh regra 550 (syscheck) |

## Evidências

- **Arquivo alterado:** `/srv/financeiro/salarios.csv`
- **O que mudou:** tamanho de `24` para `35` bytes (o FIM com `report_changes` mostra o diff)
- **Conteúdo inserido:** `joao;99999` (uma linha nova no CSV de salários)
- **Quem alterou (nível do SO):** `root`, via `sudo` executado pelo usuário `analista`
- **Tipo de evento:** `modified`

## Mapeamento MITRE ATT&CK

- **Impact:** T1565.001 Data Manipulation: Stored Data Manipulation

## Análise

**Verdadeiro positivo.** Um arquivo sensível (folha de salários) foi alterado, e o FIM capturou a mudança em tempo real, inclusive o diff (tamanho de 24 → 35 bytes). O conteúdo inserido, `joao;99999`, sugere manipulação de um valor de salário. Em dados financeiros, qualquer alteração fora de um processo autorizado é grave: pode ser fraude ou adulteração.

**Ponto importante que o FIM ensina:** o alerta diz **o que** mudou e **quando**, mas, sozinho, **não diz qual usuário** fez a mudança. Para saber "quem", o analista precisa **cruzar com outros logs** (os de `sudo`/autenticação, ou o who-data/auditd se estiver habilitado). Neste lab sabemos que foi o `analista` via `sudo` porque o fizemos, mas o relatório correto registra que o "quem" veio da **correlação com os logs de sudo**, não do alerta de integridade em si.

## Ações tomadas e recomendações

- **Contenção:** preservar o arquivo e o histórico; reverter para a versão autorizada se confirmado adulteração.
- **Recomendações:**
  - Cruzar o horário (19:40) com os logs de `sudo`/autenticação do Ubuntu para identificar o usuário responsável.
  - Verificar se havia mudança autorizada (chamado) para esse arquivo.
  - Restringir quem pode escrever em `/srv/financeiro` e habilitar who-data (auditd) no FIM para capturar o usuário automaticamente.
- **Escalonamento:** escalado para o N2, por envolver dado financeiro sensível.

## Lições aprendidas

- FIM responde **"o que mudou e quando"**; o **"quem"** quase sempre exige correlação com logs de autenticação/sudo. Um bom N1 sabe que precisa de duas fontes para fechar essa resposta.
- Cuidado com os campos do alerta: o conteúdo inserido (`joao;99999`) é **dado**, não o nome do usuário que agiu. Confundir os dois leva a acusar a pessoa errada.
- O reflexo de sempre: "existe mudança autorizada para isto?". Em arquivos financeiros, a régua é ainda mais rígida.
