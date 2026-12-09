#!/bin/bash
# sersett.sh — проверка и настройка параметров sysctl
# Ответы по умолчанию: ДА (Enter = согласие). Кодировка UTF-8, переносы LF.

# Файл настроек
SYSCTL_FILE="/etc/sysctl.conf"

# Формат: "строка|описание"
declare -a SETTINGS=(
  "net.ipv4.icmp_echo_ignore_all=1|Игнорировать ответы на ICMP echo-запросы (ping). Сервер перестанет отвечать на ping, что может затруднить внешнюю диагностику доступности."
  "net.ipv4.tcp_fastopen=3|Включить TCP Fast Open для клиента и сервера. Ускоряет установку TCP-соединений при повторных подключениях."
  "net.ipv6.conf.all.disable_ipv6=1|Отключить IPv6 на всех существующих интерфейсах. Может негативно повлиять, если IPv6 реально используется."
  "net.ipv6.conf.default.disable_ipv6=1|Отключить IPv6 для всех новых интерфейсов, которые появятся в системе."
  "net.ipv6.conf.lo.disable_ipv6=1|Отключить IPv6 на loopback-интерфейсе (lo). Затронет ::1, может нарушить работу сервисов, использующих IPv6 localhost."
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
echo "Ответ по умолчанию — ДА: просто нажмите Enter, чтобы применить пункт."
echo

for ENTRY in "${SETTINGS[@]}"; do
  LINE="${ENTRY%%|*}"
  DESC="${ENTRY#*|}"

  KEY="${LINE%%=*}"
  VALUE="${LINE#*=}"
  KEY_ESC="${KEY//./\.}"

  echo "----------------------------------------"
  echo "Настройка: $LINE"
  echo "Описание:  $DESC"

  # Ищем активную (не закомментированную) строку с этим ключом
  MATCH=$(grep -En "^[[:space:]]*${KEY_ESC}[[:space:]]*=" "$SYSCTL_FILE" | head -n1)

  if [[ -z "$MATCH" ]]; then
    # Строки нет в файле
    echo "Статус: отсутствует в файле."
    read -rp "Добавить эту настройку? [Y/n]: " ANSWER
    case "$ANSWER" in
      ""|[yY]|[yY][eE][sS]|[дД]|[дД][аА])
        echo "$LINE" >> "$SYSCTL_FILE"
        echo "-> Добавлено: $LINE"
        CHANGED=1
        ;;
      *)
        echo "-> Пропущено."
        ;;
    esac
  else
    # Строка есть — сравниваем значение
    LINE_NO="${MATCH%%:*}"
    EXISTING="${MATCH#*:}"
    CUR_VALUE=$(echo "$EXISTING" | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]]*$//')

    if [[ "$CUR_VALUE" == "$VALUE" ]]; then
      echo "Статус: уже установлено нужное значение (строка $LINE_NO). Пропуск."
      echo
      continue
    fi

    echo "Статус: найдена строка $LINE_NO со значением '$CUR_VALUE' (ожидаем '$VALUE')."
    echo "Текущая строка: $EXISTING"
    read -rp "Заменить значение на '$VALUE'? [Y/n]: " ANSWER
    case "$ANSWER" in
      ""|[yY]|[yY][eE][sS]|[дД]|[дД][аА])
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
  echo "Применяем настройки: sysctl -p ..."
  if sysctl -p; then
    echo "Готово. Настройки применены."
  else
    echo "Предупреждение: sysctl -p завершился с ошибкой. Проверьте файл вручную."
    exit 1
  fi
else
  echo "Изменений не было. sysctl -p не запускаем."
fi

echo
echo "Текущие значения:"
sysctl net.ipv4.icmp_echo_ignore_all \
       net.ipv4.tcp_fastopen \
       net.ipv6.conf.all.disable_ipv6 \
       net.ipv6.conf.default.disable_ipv6 \
       net.ipv6.conf.lo.disable_ipv6 2>/dev/null
