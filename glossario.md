# Glossário de SOC N1

Termos que uso nos relatórios, com o caso em que cada um aparece.

## Classificação de alertas

| Termo | O que significa | Exemplo no lab |
|---|---|---|
| **Verdadeiro positivo (TP)** | O alerta está certo e a atividade é maliciosa. | [Caso 01](casos/01-forca-bruta-ssh.md) |
| **Falso positivo (FP)** | O alerta está errado: aponta algo que não aconteceu. | Sem exemplo no lab; veja a comparação no [caso 10](casos/10-atividade-benigna.md) |
| **Benigno (verdadeiro positivo benigno)** | O alerta está certo, mas a atividade é inofensiva ou autorizada. | [Caso 10](casos/10-atividade-benigna.md) |
| **Falso negativo (FN)** | O ataque aconteceu e nenhum alerta disparou. | [Caso 08](casos/08-lacuna-visibilidade.md) |
| **Verdadeiro negativo (TN)** | Nada malicioso aconteceu e nada disparou. | Funcionamento normal |

## Rotina do SOC

| Termo | O que significa |
|---|---|
| **SOC** | Centro de operações de segurança: a equipe que monitora e responde a incidentes. |
| **N1 / N2 / N3** | Níveis de atendimento. O N1 faz a triagem, o N2 investiga a fundo e o N3 cuida de casos avançados e caça a ameaças. |
| **Triagem** | Primeira análise: quem, o quê, quando, de onde e em qual máquina. |
| **Escalar** | Passar o caso ao N2 com as evidências, quando há comprometimento ou algo além do alcance do N1. |
| **Conter** | Limitar o dano, por exemplo bloqueando um IP, desativando uma conta ou isolando a máquina. |
| **Encerrar** | Fechar o caso com a classificação e a justificativa registradas. |
| **Severidade** | Gravidade do alerta. No Wazuh, o nível da regra vai de 0 a 15 ou mais. |
| **Linha do tempo** | Sequência dos eventos com horário e fonte. Depende de relógios sincronizados (NTP). |
| **Correlação** | Cruzar eventos de fontes diferentes para entender o que aconteceu. |
| **Playbook** | Roteiro de resposta para um tipo de incidente. |
| **IOC** | Indicador de comprometimento, como um IP, hash, domínio ou nome de arquivo. |
| **Lacuna de visibilidade** | Atividade que o SIEM não enxerga por falta de fonte de log. |

## Ferramentas e fontes de log

| Termo | O que significa |
|---|---|
| **SIEM** | Plataforma que reúne logs, correlaciona e gera alertas. Neste lab, o Wazuh. |
| **XDR** | Detecção e resposta que junta endpoint, rede e outras fontes. |
| **Agente** | Programa instalado na máquina que envia os logs ao SIEM. |
| **Sysmon** | Ferramenta da Microsoft que registra processos, linha de comando e processo pai. |
| **FIM** | Monitoramento de integridade de arquivos: avisa o que mudou e quando. |
| **IDS** | Sistema de detecção de intrusão. O Suricata é um exemplo para rede. |
| **DQL** | Linguagem de busca usada no painel do Wazuh. |
| **Processo pai** | O processo que iniciou outro. Ajuda a reconstruir a cadeia do ataque. |

## Ataques e vulnerabilidades

| Termo | O que significa |
|---|---|
| **MITRE ATT&CK** | Base pública de táticas (o objetivo do atacante) e técnicas (como ele age). |
| **Força bruta** | Testar muitas senhas até acertar. |
| **Persistência** | Manter o acesso mesmo após reinício ou troca de senha. |
| **Escalação de privilégio** | Ganhar permissões maiores, como as de administrador. |
| **Ofuscação** | Esconder o conteúdo de um comando, por exemplo em Base64. |
| **Reconhecimento / descoberta** | Levantar informações do alvo, como usuários, máquinas e portas. |
| **EICAR** | Arquivo de teste inofensivo que os antivírus tratam como malware. |
| **CVE** | Identificador público de uma vulnerabilidade. |
| **CVSS** | Nota de 0 a 10 para a gravidade de uma vulnerabilidade. |
| **RCE** | Execução remota de código. |

## Eventos do Windows usados nos casos

| ID | Significado | Caso |
|---|---|---|
| 4624 | Logon com sucesso | 02 |
| 4625 | Falha de logon | 02 |
| 4698 | Tarefa agendada criada | 05 |
| 4720 | Conta de usuário criada | 03 |
| 4732 | Membro adicionado a grupo local | 03 |
| Sysmon 1 | Processo criado | 03, 04 |
| Defender 1116 | Ameaça detectada | 06 |
| Defender 1117 | Ação tomada contra a ameaça | 06 |
