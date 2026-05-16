#!/bin/bash

# Цвета для вывода
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== Комплексная проверка системы (Linux Troubleshooting Framework) ===${NC}"

# Проверка на права root
IS_ROOT=false
if [ "$EUID" -eq 0 ]; then
    IS_ROOT=true
fi

# проверкa наличия инструментов
check_tool() {
    if ! command -v "$1" &> /dev/null; then
        echo -e "${RED}[ОТСУТСТВУЕТ ИНСТРУМЕНТ]${NC} $1 (проверка пропущена)"
        return 1
    fi
    return 0
}

# 1. Проверка базовых ресурсов (CPU, RAM, Disk)
echo -e "\n--- 1. Базовые ресурсы (Health Check) ---"

if check_tool "df"; then
    echo "Проверка места на диске (df -h):"
    df -h -x tmpfs -x devtmpfs -x squashfs || echo "Нет данных по дискам"
    echo -e "\nПроверка inodes (df -i):"
    df -i -x tmpfs -x devtmpfs -x squashfs || echo "Нет данных по inodes"
fi

if check_tool "free"; then
    echo -e "\nОперативная память (RAM):"
    free -h
fi

if check_tool "uptime"; then
    echo -n -e "\nСредняя нагрузка (Load Average): "
    uptime | awk -F'load average:' '{ print $2 }'
fi

# 2. Проверка Dmesg
echo -e "\n--- 2. Системные логи и ошибки ядра (Red Flags) ---"
if check_tool "dmesg"; then
    if dmesg &> /dev/null; then
        echo "Поиск следов OOM-killer:"
        dmesg | grep -i -E "oom-kill|oom_reaper" || echo "OOM-killer не обнаружен."
        
        echo -e "\nПоиск ошибок файловой системы (ReadOnly/IO error):"
        dmesg | grep -E -i "read-only|I/O error|ext4_lookup|btrfs_error" || echo "Критических ошибок FS в dmesg не найдено."
    else
        echo -e "${YELLOW}[ПРЕДУПРЕЖДЕНИЕ] Нет прав на чтение dmesg (запустите скрипт через sudo)${NC}"
    fi
fi

# 3. доступ в интернет
echo -e "\n--- 3. Сетевой стек и интернет ---"
if check_tool "ping"; then
    echo -n "Проверка связи с интернетом (8.8.8.8): "
    if ping -c 1 -W 2 -w 2 8.8.8.8 &> /dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}FAILED${NC}"
    fi
fi

if check_tool "dig"; then
    echo -n "Проверка DNS (google.com): "
    if dig +short google.com +time=2 +tries=1 &> /dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}FAILED${NC}"
    fi
fi

if check_tool "ip"; then
    echo -e "\nТаблица маршрутов (Routes):"
    ip route show
fi

if check_tool "ss"; then
    echo -e "\nАктивные порты (Listening Ports):"
    ss -tulnp 2>/dev/null | head -n 12 || ss -tuln | head -n 12
fi

# 4. Firewall
echo -e "\n--- 4. Настройки Firewall ---"
if [ "$IS_ROOT" = true ]; then
    if check_tool "iptables"; then
        echo "Правила Iptables (кратко):"
        iptables -L -n | head -n 15
    elif check_tool "nft"; then
        echo "Правила Nftables (кратко):"
        nft list ruleset | head -n 15
    else
        echo "Firewall инструменты не найдены."
    fi
else
    echo -e "${YELLOW}[ПРОПУЩЕНО] Для проверки Firewall требуются права root (sudo).${NC}"
fi

# 5. Systemd
echo -e "\n--- 5. Статус системных сервисов ---"
if check_tool "systemctl"; then
    echo "Упавшие сервисы (Failed Units):"
    failed_count=$(systemctl list-units --failed --plain | wc -l)
    
    if [ "$failed_count" -le 3 ]; then
        echo -e "${GREEN}Все сервисы работают в штатном режиме.${NC}"
    else
        systemctl --failed --no-pager
    fi
fi

echo -e "\n${YELLOW}=== Проверка завершена ===${NC}"
