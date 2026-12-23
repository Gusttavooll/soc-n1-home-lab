#!/bin/bash
# Roda DENTRO do Ubuntu do lab (chamado pelo criar-lab.ps1 via guestcontrol, com sudo).
# Configura: SSH com senha, usuario "vitima", agente Wazuh, monitoramento de integridade e ferramentas de ataque.
set -euo pipefail
exec > >(tee -a /var/log/soc-lab-setup.log) 2>&1

MANAGER="__MANAGER__"
WAZUH_VERSION="__WAZUH_VERSION__"
LAB_USER="__LAB_USER__"
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y openssh-server hydra nmap smbclient curl gnupg apt-transport-https jq

# SSH aceitando senha (alvo do exercicio de forca bruta). 00- para vencer outros arquivos do sshd_config.d
echo "PasswordAuthentication yes" > /etc/ssh/sshd_config.d/00-soc-lab.conf
systemctl enable ssh
systemctl restart ssh

# Usuario com senha fraca, de proposito
id suporte >/dev/null 2>&1 || useradd -m -s /bin/bash suporte
echo 'suporte:suporte123' | chpasswd

# Lista de senhas pequena para os exercicios
install -d -o "$LAB_USER" -g "$LAB_USER" "/home/$LAB_USER/lab"
cat > "/home/$LAB_USER/lab/senhas.txt" <<'EOF'
123456
password
admin
qwerty
senha123
mudar123
brasil2024
Verao2024!
suporte
suporte123
EOF
chown "$LAB_USER:$LAB_USER" "/home/$LAB_USER/lab/senhas.txt"

# Pasta "sensivel" monitorada em tempo real (exercicio de integridade de arquivos)
mkdir -p /srv/financeiro
echo "nome;salario" > /srv/financeiro/salarios.csv

# Agente Wazuh (repositorio oficial), mesma versao do servidor
if ! dpkg -s wazuh-agent >/dev/null 2>&1; then
  curl -fsSL https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --dearmor -o /usr/share/keyrings/wazuh.gpg
  chmod 644 /usr/share/keyrings/wazuh.gpg
  echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" > /etc/apt/sources.list.d/wazuh.list
  apt-get update
  if [ -n "$WAZUH_VERSION" ]; then PKG="wazuh-agent=${WAZUH_VERSION}-1"; else PKG="wazuh-agent"; fi
  WAZUH_MANAGER="$MANAGER" WAZUH_REGISTRATION_SERVER="$MANAGER" WAZUH_AGENT_NAME="ubuntu-soc" apt-get install -y "$PKG"
  apt-mark hold wazuh-agent
fi

CONF=/var/ossec/etc/ossec.conf
if ! grep -q "/srv/financeiro" "$CONF"; then
  cat >> "$CONF" <<'EOF'

<!-- SOC-Lab: monitoramento extra -->
<ossec_config>
  <syscheck>
    <directories check_all="yes" realtime="yes" report_changes="yes">/srv/financeiro</directories>
  </syscheck>
</ossec_config>
EOF
fi

systemctl daemon-reload
systemctl enable wazuh-agent
systemctl restart wazuh-agent
sleep 5
systemctl is-active wazuh-agent
echo "SOC-Lab: Ubuntu configurado."
