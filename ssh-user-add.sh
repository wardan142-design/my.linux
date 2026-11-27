#!/bin/bash

# Запускать в одну команду: ./ssh-user-add.sh ПОЛЬЗОВАТЕЛЬ "ПУБЛИЧНЫЙ КЛЮЧ"

if [ "$#" -ne 2 ]; then
    echo "Использование: $0 <имя_пользователя> '<публичный_ssh_ключ>'"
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
    echo "Неподдерживаемый дистрибутив"
    exit 1
fi

# Разрешаем группе администраторов sudo без пароля
echo "%$ADMIN_GROUP ALL=(ALL:ALL) NOPASSWD:ALL" > "/etc/sudoers.d/99-$ADMIN_GROUP-nopasswd"
chmod 440 "/etc/sudoers.d/99-$ADMIN_GROUP-nopasswd"

# Создаем пользователя и добавляем в нужную группу
useradd -m -s /bin/bash -G "$ADMIN_GROUP" "$USER_NAME"

# Настраиваем SSH-ключ
install -d -m 700 -o "$USER_NAME" -g "$USER_NAME" "/home/$USER_NAME/.ssh"
echo "$SSH_KEY" | install -m 600 -o "$USER_NAME" -g "$USER_NAME" /dev/stdin "/home/$USER_NAME/.ssh/authorized_keys"

# Восстанавливаем контекст SELinux (критично для RHEL/Rocky/Alma)
if command -v restorecon &> /dev/null; then
    restorecon -Rv "/home/$USER_NAME/.ssh"
fi

echo "Готово! Пользователь $USER_NAME создан, добавлен в группу $ADMIN_GROUP, SSH-ключ настроен."
