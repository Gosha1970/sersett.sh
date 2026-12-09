#!/bin/bash

# Файл конфигурации
SYSCTL_FILE="/etc/sysctl.conf"

# Массив: "строка|пояснение"
declare -a SETTINGS=(
    "net.ipv4.icmp_echo_ignore_all=1|Отключает ответ на ICMP echo-запросы (ping). Сервер перестаёт отвечать на ping, что снижает заметность при простом сканировании."
    "net.ipv4.tcp_fastopen=3|Включает TCP Fast Open для клиента и сервера. Снижает задержку при установке повторных TCP-соединений."
    "net.ipv6.conf.all.disable_ipv6=1|Отключает IPv6 на всех существующих интерфейсах. Упрощает маршрутизацию, если IPv6 не используется."
    "net.ipv6.conf.default.disable_ipv6=1|Отключает IPv6 по умолчанию для всех новых интерфейсов, которые появятся в системе."
    "net.ipv6.conf.lo.disable_ipv6=1|Отключает IPv6 на loopback-интерфейсе (lo). Убирает ::1, чтобы приложения не пытались использовать IPv6 localhost."
)

# Флаг: были ли изменения
CHANGED=0

# Проверка прав root
if [[ $EUID -ne 0 ]]; then
    echo "Ошибка: скрипт нужно запускать с правами root (sudo)."
    exit 1
fi

# Проверка существования файла
if [[ ! -f "$SYSCTL_FILE" ]]; then
    echo "Ошибка: файл $SYSCTL_FILE не найден."
    exit 1
fi

echo "=== Проверка настроек в $SYSCTL_FILE ==="
echo

for ENTRY in "${SETTINGS[@]}"; do
    LINE="${ENTRY%%|*}"
    DESC="${ENTRY#*|}"

    KEY="${LINE%%=*}"
    VALUE="${LINE#*=}"
    KEY_ESC="${KEY//./\\.}"

    echo "----------------------------------------"
    echo "Настройка: $LINE"
    echo "Назначение: $DESC"

    # Ищем активную (не закомментированную) строку с этим ключом
    # Формат: необязательные пробелы, ключ, необязательные пробелы, =, значение
    MATCH=$(grep -En "^[[:space:]]*${KEY_ESC}[[:space:]]*=" "$SYSCTL_FILE" | head -n1)

    if [[ -z "$MATCH" ]]; then
        # Строки нет вообще
        echo "Статус: отсутствует в файле."
        read -rp "Добавить эту настройку? [y/N]: " ANSWER
        case "$ANSWER" in
            [yY]|[yY][eE][sS])
                echo "$LINE" >> "$SYSCTL_FILE"
                echo "-> Добавлено: $LINE"
                CHANGED=1
                ;;
            *)
                echo "-> Пропущено."
                ;;
        esac
    else
        # Строка есть — проверим значение
        LINE_NO="${MATCH%%:*}"
        EXISTING="${MATCH#*:}"
        # Извлекаем текущее значение после =
        CUR_VALUE=$(echo "$EXISTING" | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]]*$//')

        if [[ "$CUR_VALUE" == "$VALUE" ]]; then
            echo "Статус: уже присутствует с нужным значением (строка $LINE_NO). Пропускаем."
            echo
            continue
        fi

        echo "Статус: найдена строка $LINE_NO со значением '$CUR_VALUE' (требуется '$VALUE')."
        echo "Текущая строка: $EXISTING"
        read -rp "Заменить значение на '$VALUE'? [y/N]: " ANSWER
        case "$ANSWER" in
            [yY]|[yY][eE][sS])
                # Заменяем именно эту строку (по номеру), сохраняя остальные
                # Используем sed с номером строки
                sed -i "${LINE_NO}s|.*|${LINE}|" "$SYSCTL_FILE"
                echo "-> Строка $LINE_NO заменена на: $LINE"
                CHANGED=1
                ;;
            *)
                echo "-> Оставлено как есть."
                ;;
        esac
    fi
    echo
done

echo "========================================"
if [[ $CHANGED -eq 1 ]]; then
    echo "Применяем изменения через sysctl -p ..."
    if sysctl -p; then
        echo "Готово. Настройки применены."
    else
        echo "Внимание: sysctl -p завершился с ошибкой. Проверьте вывод выше."
        exit 1
    fi
else
    echo "Изменений не было. sysctl -p не требуется."
fi

echo
echo "Текущие значения:"
sysctl net.ipv4.icmp_echo_ignore_all \
       net.ipv4.tcp_fastopen \
       net.ipv6.conf.all.disable_ipv6 \
       net.ipv6.conf.default.disable_ipv6 \
       net.ipv6.conf.lo.disable_ipv6 2>/dev/null