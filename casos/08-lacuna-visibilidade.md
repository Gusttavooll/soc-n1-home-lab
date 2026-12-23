# Caso 08: O que o SIEM não vê (varredura de portas)

**Data/hora:** 2026-12-22, 20:31 (horário da máquina)
**Analista:** Gustavo
**Tipo:** Exercício de lacuna de visibilidade (não gerou alerta)

## Cenário

O atacante faz uma varredura de portas (port scan) contra a estação `win11-soc` para descobrir quais serviços estão expostos. O objetivo do exercício **não** é achar um alerta, e sim perceber **o que o SIEM atual não consegue ver** e escrever isso como uma recomendação.

## Simulação da ação

Executado no Ubuntu (atacante):

```bash
sudo nmap -sS -p 1-1000 10.10.10.20
```

Resultado: a varredura encontrou 3 portas abertas no Windows:

- **135/tcp** msrpc
- **139/tcp** netbios-ssn
- **445/tcp** microsoft-ds

![Saída do nmap](../img/08-acao.png)

## O que apareceu no Wazuh

Buscas em `agent.name:win11-soc` e `agent.name:ubuntu-soc` no horário da varredura:

- **Nenhum alerta correspondente à varredura de portas.** Os eventos presentes são de outras atividades (processos, logon, sudo, FIM), não do scan.
- **Detalhe:** o Ubuntu registrou um `Successful sudo to ROOT executed` (regra 5402) às 20:21:43, com a sessão fechada 7 segundos depois. A duração combina com a do nmap (5,26 s), então é provavelmente o `sudo` que iniciou a varredura. O horário não bate com o do terminal (20:31) porque o relógio do servidor Wazuh parecia atrasado, como também se vê no caso 10. Isso só aparece porque a máquina atacante do lab tem agente; um atacante real não teria.

![Eventos do Windows no período](../img/08-win11.png)
![Eventos do Ubuntu no período](../img/08-ubuntu.png)

## Análise: por que não houve alerta

O Wazuh, da forma como está montado neste lab, coleta **logs de host** (Windows Events, Sysmon, logs do Linux, integridade de arquivos). Uma varredura de portas acontece no **nível de rede**: o atacante envia pacotes e lê as respostas, sem necessariamente gerar um log no sistema operacional do alvo. Como **não há nenhuma fonte de log de rede** sendo coletada (nem IDS de rede, nem log de firewall), o scan passa **invisível** para o SIEM.

Isso é uma **lacuna de visibilidade**: o ataque aconteceu, mas a ferramenta não tinha de onde enxergá-lo.

## Parágrafo de lacuna de visibilidade (para o relatório)

> Durante o teste, uma varredura de portas (nmap -sS) contra a estação Windows identificou os serviços 135, 139 e 445 abertos, mas **não gerou nenhum alerta no SIEM**. A causa é a ausência de fontes de telemetria de rede: o Wazuh coleta apenas logs de host, e uma varredura ocorre no nível de rede, muitas vezes sem deixar registro no sistema operacional do alvo. Para fechar essa lacuna, recomendo adicionar: (1) um **IDS de rede** como o **Suricata** (que detecta padrões de scan e pode ser integrado ao Wazuh), (2) a coleta dos **logs de firewall** (do Windows Defender Firewall e/ou do firewall de borda), e (3) regras de correlação que alertem quando um único IP tenta conexões em muitas portas/hosts em pouco tempo. Sem essa visibilidade de rede, varreduras e movimentações laterais tendem a passar despercebidas.

## Mapeamento MITRE ATT&CK

- **Discovery:** T1046 Network Service Discovery

## Lições aprendidas

- Um SIEM só enxerga aquilo que **recebe como log**. "Não ter alerta" nem sempre significa "não aconteceu nada": pode significar "não tenho a fonte certa".
- Saber **onde estão as lacunas** da própria detecção é uma habilidade de analista madura. Reconhecer "isto eu não veria com o que tenho hoje" vale muito numa entrevista.
- Para cobrir rede: **Suricata/IDS**, **logs de firewall** e regras que detectem muitos destinos/portas a partir de uma mesma origem.
