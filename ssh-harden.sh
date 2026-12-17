#!/bin/bash
set -e

# Запуск через wget:
# wget -qO- https://raw.githubusercontent.com/wardan142-design/my.linux/refs/heads/main/ssh-harden.sh | bash
# curl -sL https://raw.githubusercontent.com/wardan142-design/my.linux/refs/heads/main/ssh-harden.sh | bash

if [ "$EUID" -ne 0 ]; then
    echo "Ошибка: запустите скрипт от имени root (или через sudo)."
    exit 1
fi

# Защита от случайной блокировки: проверяем, есть ли хоть один непустой authorized_keys у обычных пользователей
if ! find /home -maxdepth 3 -path "*/.ssh/authorized_keys" -size +0c 2>/dev/null | grep -q .; then
    echo "ОШИБКА БЕЗОПАСНОСТИ: Не найден ни один непустой файл authorized_keys в /home/!"
    echo "Сначала создайте пользователя и добавьте ключ через ssh-user-add.sh, иначе вы потеряете доступ к серверу."
    exit 1
fi

echo "1. Настраиваем сохранение переменной SUDO_USER..."
if command -v sudo &> /dev/null; then
    echo 'Defaults env_keep += "SUDO_USER"' > /etc/sudoers.d/99-keep-sudo-user
    chmod 440 /etc/sudoers.d/99-keep-sudo-user
    visudo -cf /etc/sudoers.d/99-keep-sudo-user > /dev/null
fi

echo "2. Настраиваем раздельную историю Bash для каждого администратора..."
cat << 'EOF' > /etc/profile.d/custom-history.sh
if [[ $- == *i* ]]; then
    REAL_USER="${SUDO_USER:-$USER}"

    if [ "$EUID" -eq 0 ] && [ "$REAL_USER" != "root" ]; then
        export HISTFILE="/root/.bash_history_${REAL_USER}"
    fi

    export HISTTIMEFORMAT="%F %T "
    export HISTSIZE=10000
    export HISTFILESIZE=20000
    shopt -s histappend
    PROMPT_COMMAND="history -a; ${PROMPT_COMMAND}"
fi
EOF
chmod +x /etc/profile.d/custom-history.sh

echo "3. Отключаем вход по паролю и прямой вход под root в SSH..."
mkdir -p /etc/ssh/sshd_config.d
cat << 'EOF' > /etc/ssh/sshd_config.d/00-custom-auth.conf
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PubkeyAuthentication yes
EOF

# Проверяем конфиг SSH перед перезапуском
sshd -t

# Определяем имя службы SSH (в Debian/Ubuntu это ssh, в Rocky/RHEL — sshd)
if systemctl list-unit-files | grep -q '^sshd\.service'; then
    SSH_SERVICE="sshd"
elif systemctl list-unit-files | grep -q '^ssh\.service'; then
    SSH_SERVICE="ssh"
else
    echo "Ошибка: служба SSH не найдена в systemd."
    exit 1
fi

systemctl restart "$SSH_SERVICE"

echo "Готово! Вход по паролю и под root отключен (служба $SSH_SERVICE перезапущена), раздельная история настроена."
