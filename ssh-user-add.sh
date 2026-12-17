#!/bin/bash
set -e

# Запускать локально в одну команду: ./ssh-user-add.sh ПОЛЬЗОВАТЕЛЬ "ПУБЛИЧНЫЙ КЛЮЧ"

# Запуск через wget:
# wget -qO- https://raw.githubusercontent.com/wardan142-design/my.linux/refs/heads/main/ssh-user-add.sh | bash -s -- ПОЛЬЗОВАТЕЛЬ "ПУБЛИЧНЫЙ КЛЮЧ"
# curl -sL https://raw.githubusercontent.com/wardan142-design/my.linux/refs/heads/main/ssh-user-add.sh | bash -s -- ПОЛЬЗОВАТЕЛЬ "ПУБЛИЧНЫЙ КЛЮЧ"

if [ "$EUID" -ne 0 ]; then
    echo "Ошибка: запустите скрипт от имени root (или через sudo)."
    exit 1
fi

if [ "$#" -ne 2 ]; then
    echo "Использование: bash -s -- <имя_пользователя> '<публичный_ssh_ключ>'"
    exit 1
fi

USER_NAME="$1"
SSH_KEY="$2"

# Определяем пакетный менеджер и группу администраторов
if command -v apt-get &> /dev/null; then
    ADMIN_GROUP="sudo"
    if ! command -v sudo &> /dev/null; then
        apt-get update && apt-get install -y sudo
    fi
elif command -v dnf &> /dev/null; then
    ADMIN_GROUP="wheel"
    if ! command -v sudo &> /dev/null; then
        dnf install -y sudo
    fi
elif command -v yum &> /dev/null; then
    ADMIN_GROUP="wheel"
    if ! command -v sudo &> /dev/null; then
        yum install -y sudo
    fi
else
    echo "Ошибка: неподдерживаемый дистрибутив"
    exit 1
fi

# Разрешаем группе администраторов sudo без пароля и проверяем синтаксис
SUDOERS_FILE="/etc/sudoers.d/99-$ADMIN_GROUP-nopasswd"
echo "%$ADMIN_GROUP ALL=(ALL:ALL) NOPASSWD:ALL" > "$SUDOERS_FILE"
chmod 440 "$SUDOERS_FILE"
visudo -cf "$SUDOERS_FILE" > /dev/null

# Создаем пользователя, если его еще нет, и гарантированно добавляем в группу администраторов
if id "$USER_NAME" &>/dev/null; then
    echo "Пользователь $USER_NAME уже существует, обновляем права и SSH-ключ..."
else
    useradd -m -s /bin/bash "$USER_NAME"
fi
usermod -aG "$ADMIN_GROUP" "$USER_NAME"

# Настраиваем каталог и файл SSH-ключей
SSH_DIR="/home/$USER_NAME/.ssh"
AUTH_KEYS="$SSH_DIR/authorized_keys"

install -d -m 700 -o "$USER_NAME" -g "$USER_NAME" "$SSH_DIR"
touch "$AUTH_KEYS"
chmod 600 "$AUTH_KEYS"
chown "$USER_NAME:$USER_NAME" "$AUTH_KEYS"

# Извлекаем только тип ключа и сам ключ (без комментария в конце)
KEY_BODY=$(echo "$SSH_KEY" | awk '{print $1" "$2}')

# Проверяем наличие самого ключа (без учета комментария)
if ! grep -qF "$KEY_BODY" "$AUTH_KEYS"; then
    echo "command=\"sudo -i\" $SSH_KEY" >> "$AUTH_KEYS"
    echo "Новый SSH-ключ с автозапуском sudo -i добавлен."
else
    # Если ключ уже есть, но перед ним нет command=, добавляем префикс в начало строки
    sed -i "/$KEY_BODY/ { /command=/! s|^|command=\"sudo -i\" | }" "$AUTH_KEYS"
    echo "SSH-ключ уже был в authorized_keys (проверен/обновлен префикс sudo -i)."
fi


# Восстанавливаем контекст SELinux (критично для RHEL/Rocky/Alma)
if command -v restorecon &> /dev/null; then
    restorecon -Rv "$SSH_DIR"
fi

echo "Готово! Пользователь $USER_NAME настроен, добавлен в группу $ADMIN_GROUP, SSH-ключ активен."
