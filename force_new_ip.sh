#!/bin/bash

# Script para cambiar MAC y forzar nueva IP
# Uso: sudo bash force_new_ip.sh

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

clear
echo -e "${MAGENTA}"
echo "╔═══════════════════════════════════════════╗"
echo "║    FORZAR NUEVA IP (Cambio de MAC)       ║"
echo "╚═══════════════════════════════════════════╝"
echo -e "${NC}"

# Verificar root
if [ "$EUID" -ne 0 ]; then 
    echo -e "${RED}[✗] Este script requiere permisos de root${NC}"
    exit 1
fi

# Detectar interfaz
INTERFACES=$(ip -o link show | awk -F': ' '{print $2}' | grep -v "lo")
echo -e "${GREEN}Interfaces disponibles:${NC}"
select INTERFACE in $INTERFACES "Salir"; do
    if [ "$INTERFACE" = "Salir" ]; then
        exit 0
    elif [ -n "$INTERFACE" ]; then
        break
    fi
done

# Información actual
CURRENT_IP=$(ip -4 addr show $INTERFACE | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
CURRENT_MAC=$(ip link show $INTERFACE | grep -oP '(?<=ether\s)[0-9a-f:]+' | head -1)

echo -e "\n${BLUE}[i] Información actual:${NC}"
echo -e "    Interfaz: ${CYAN}$INTERFACE${NC}"
echo -e "    IP:       ${CYAN}${CURRENT_IP:-Sin IP}${NC}"
echo -e "    MAC:      ${CYAN}$CURRENT_MAC${NC}"

# Verificar si macchanger está instalado
if ! command -v macchanger &> /dev/null; then
    echo -e "\n${YELLOW}[!] macchanger no está instalado${NC}"
    read -p "¿Deseas instalarlo? (s/n): " INSTALAR
    if [ "$INSTALAR" = "s" ] || [ "$INSTALAR" = "S" ]; then
        echo -e "${BLUE}[~] Instalando macchanger...${NC}"
        apt-get update -qq && apt-get install -y macchanger
    else
        echo -e "${YELLOW}[!] Usando método manual para cambiar MAC${NC}"
    fi
fi

# Menú de opciones
echo -e "\n${GREEN}¿Cómo quieres cambiar la MAC?${NC}"
echo "1) MAC aleatoria (recomendado para nueva IP)"
echo "2) MAC específica"
echo "3) Restaurar MAC original"
echo "4) Solo renovar DHCP sin cambiar MAC"
echo ""
read -p "Selecciona [1-4]: " OPCION

# Desactivar interfaz
echo -e "\n${BLUE}[~] Desactivando interfaz...${NC}"
ip link set $INTERFACE down
sleep 1

case $OPCION in
    1)
        # MAC aleatoria
        echo -e "${BLUE}[~] Generando MAC aleatoria...${NC}"
        if command -v macchanger &> /dev/null; then
            macchanger -r $INTERFACE
        else
            # Generar MAC aleatoria manualmente
            NEW_MAC=$(printf '02:%02X:%02X:%02X:%02X:%02X' $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)))
            ip link set dev $INTERFACE address $NEW_MAC
            echo -e "${GREEN}[✓] Nueva MAC: $NEW_MAC${NC}"
        fi
        ;;
    
    2)
        # MAC específica
        read -p "Introduce la nueva MAC (formato: 00:11:22:33:44:55): " NEW_MAC
        if [[ $NEW_MAC =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]; then
            echo -e "${BLUE}[~] Cambiando MAC a $NEW_MAC...${NC}"
            ip link set dev $INTERFACE address $NEW_MAC
            echo -e "${GREEN}[✓] MAC cambiada${NC}"
        else
            echo -e "${RED}[✗] Formato de MAC inválido${NC}"
            ip link set $INTERFACE up
            exit 1
        fi
        ;;
    
    3)
        # Restaurar MAC original
        if command -v macchanger &> /dev/null; then
            echo -e "${BLUE}[~] Restaurando MAC original...${NC}"
            macchanger -p $INTERFACE
        else
            echo -e "${YELLOW}[!] No se puede restaurar automáticamente sin macchanger${NC}"
            echo -e "${YELLOW}[!] Introduce la MAC original manualmente${NC}"
        fi
        ;;
    
    4)
        echo -e "${BLUE}[~] MAC no cambiada${NC}"
        ;;
    
    *)
        echo -e "${RED}[✗] Opción inválida${NC}"
        ip link set $INTERFACE up
        exit 1
        ;;
esac

# Reactivar interfaz
echo -e "${BLUE}[~] Reactivando interfaz...${NC}"
ip link set $INTERFACE up
sleep 2

# Limpiar IP anterior
echo -e "${BLUE}[~] Limpiando configuración anterior...${NC}"
ip addr flush dev $INTERFACE 2>/dev/null

# Detectar cliente DHCP
echo -e "${BLUE}[~] Detectando cliente DHCP...${NC}"
if command -v dhclient &> /dev/null; then
    DHCP_CLIENT="dhclient"
elif command -v dhcpcd &> /dev/null; then
    DHCP_CLIENT="dhcpcd"
elif command -v nmcli &> /dev/null; then
    DHCP_CLIENT="nmcli"
else
    echo -e "${RED}[✗] No hay cliente DHCP instalado${NC}"
    echo -e "${YELLOW}[!] Instala: apt install isc-dhcp-client${NC}"
    exit 1
fi

echo -e "${GREEN}[✓] Usando: $DHCP_CLIENT${NC}"

# Liberar DHCP anterior
echo -e "${BLUE}[~] Liberando lease DHCP anterior...${NC}"
case $DHCP_CLIENT in
    dhclient)
        killall dhclient 2>/dev/null
        dhclient -r $INTERFACE 2>/dev/null
        rm -f /var/lib/dhcp/dhclient.leases 2>/dev/null
        ;;
    dhcpcd)
        dhcpcd -k $INTERFACE 2>/dev/null
        ;;
    nmcli)
        nmcli con down "$(nmcli -t -f NAME,DEVICE con show --active | grep $INTERFACE | cut -d: -f1)" 2>/dev/null
        ;;
esac

sleep 1

# Solicitar nueva IP
echo -e "${BLUE}[~] Solicitando nueva IP al servidor DHCP...${NC}"
case $DHCP_CLIENT in
    dhclient)
        dhclient -v $INTERFACE 2>&1 | grep -i "bound to" &
        ;;
    dhcpcd)
        dhcpcd $INTERFACE 2>&1 &
        ;;
    nmcli)
        CONNECTION=$(nmcli -t -f NAME,DEVICE con show | grep $INTERFACE | cut -d: -f1 | head -1)
        if [ -n "$CONNECTION" ]; then
            nmcli con up "$CONNECTION"
        fi
        ;;
esac

# Esperar nueva IP
echo -e "${BLUE}[~] Esperando respuesta del servidor DHCP...${NC}"
for i in {1..15}; do
    NEW_IP=$(ip -4 addr show $INTERFACE | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
    if [ -n "$NEW_IP" ]; then
        break
    fi
    sleep 1
    echo -ne "${YELLOW}.${NC}"
done
echo ""

# Mostrar resultados
NEW_MAC=$(ip link show $INTERFACE | grep -oP '(?<=ether\s)[0-9a-f:]+' | head -1)

echo -e "\n${CYAN}╔════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║              RESULTADO FINAL                   ║${NC}"
echo -e "${CYAN}╚════════════════════════════════════════════════╝${NC}"

echo -e "\n${BLUE}[i] MAC Address:${NC}"
echo -e "    Anterior: ${YELLOW}$CURRENT_MAC${NC}"
echo -e "    Nueva:    ${GREEN}$NEW_MAC${NC}"

echo -e "\n${BLUE}[i] Dirección IP:${NC}"
echo -e "    Anterior: ${YELLOW}${CURRENT_IP:-Sin IP}${NC}"
echo -e "    Nueva:    ${GREEN}${NEW_IP:-Sin IP}${NC}"

if [ -n "$NEW_IP" ]; then
    if [ "$NEW_IP" != "$CURRENT_IP" ]; then
        echo -e "\n${GREEN}╔════════════════════════════════════════╗${NC}"
        echo -e "${GREEN}║    ✓ IP CAMBIADA EXITOSAMENTE          ║${NC}"
        echo -e "${GREEN}╚════════════════════════════════════════╝${NC}"
    else
        echo -e "\n${YELLOW}╔════════════════════════════════════════╗${NC}"
        echo -e "${YELLOW}║    ! MISMA IP ASIGNADA                 ║${NC}"
        echo -e "${YELLOW}╚════════════════════════════════════════╝${NC}"
        echo -e "${YELLOW}[!] El servidor DHCP asignó la misma IP${NC}"
        echo -e "${YELLOW}[!] Puede haber una reserva DHCP configurada${NC}"
    fi
else
    echo -e "\n${RED}╔════════════════════════════════════════╗${NC}"
    echo -e "${RED}║    ✗ NO SE OBTUVO IP                   ║${NC}"
    echo -e "${RED}╚════════════════════════════════════════╝${NC}"
fi

# Información adicional
echo -e "\n${BLUE}[i] Información de red actual:${NC}"
ip addr show $INTERFACE | grep "inet "
ip route show dev $INTERFACE | grep default

echo -e "\n${GREEN}¡Proceso completado! 🚀${NC}"
