# Force New IP – MAC Change & DHCP Renewal Script

Script en **Bash** diseñado para **pentesting, red team y laboratorios de redes**, que permite forzar la obtención de una nueva dirección IP mediante el cambio de MAC y la renovación completa del lease DHCP.

---

## 🚀 Características

- Detección automática de interfaces de red
- Cambio de MAC:
  - Aleatoria
  - Específica
  - Restaurar MAC original
- Renovación DHCP completa
- Compatible con:
  - `dhclient`
  - `dhcpcd`
  - `nmcli`
- Limpieza de leases DHCP previos
- Interfaz interactiva con feedback visual
- Fallback manual si `macchanger` no está instalado

---

## 🧠 Casos de uso

- Laboratorios de pentesting interno
- Pruebas de comportamiento de servidores DHCP
- Simulación de rotación de identidad en red
- Entornos de estudio OSCP / eWPT / Red Team
- Análisis de reservas DHCP y controles NAC

---

## 📦 Requisitos

- Linux
- Permisos de root
- Paquetes opcionales:
  ```bash
  sudo apt install macchanger isc-dhcp-client
