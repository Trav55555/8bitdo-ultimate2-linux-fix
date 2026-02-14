#!/usr/bin/env bash
set -euo pipefail

echo "=== 8BitDo Ultimate 2 - Steam/Proton controller fix ==="
echo

if [[ $EUID -eq 0 ]]; then
  echo "ERROR: Run as your normal user, not root. The script will sudo when needed."
  exit 1
fi

RULE_FILE="/etc/udev/rules.d/99-8bitdo-controller.rules"

read -r -d '' RULE_CONTENT << 'RULES' || true
# uinput: Steam Input needs this to create virtual gamepads
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"

# hidraw: Proton winebus reads controller input through hidraw, not /dev/input
KERNEL=="hidraw*", ATTRS{idVendor}=="2dc8", TAG+="uaccess"
RULES

echo "[1/5] Installing udev rules..."
if [[ -f "$RULE_FILE" ]] && grep -qF '2dc8' "$RULE_FILE"; then
  echo "  [ok] Rules already installed at $RULE_FILE"
else
  echo "$RULE_CONTENT" | sudo tee "$RULE_FILE" > /dev/null
  echo "  [ok] Created $RULE_FILE"
fi

echo "[2/5] Reloading udev and retriggering devices..."
sudo udevadm control --reload-rules
sudo udevadm trigger /dev/uinput
for hidraw in /sys/class/hidraw/hidraw*/device/uevent; do
  if grep -q "2DC8" "$hidraw" 2>/dev/null; then
    dev="/dev/$(basename "$(dirname "$(dirname "$hidraw")")")"
    sudo udevadm trigger "$dev" 2>/dev/null
  fi
done
echo "  [ok] udev reloaded"

echo "[3/5] Verifying /dev/uinput access..."
sleep 1
if getfacl /dev/uinput 2>/dev/null | grep -q "user:$(whoami):rw"; then
  echo "  [ok] /dev/uinput accessible"
else
  echo "  [warn] /dev/uinput ACL not set — may need logout/login"
fi

echo "[4/5] Verifying hidraw access for 8BitDo..."
HIDRAW_OK=0
for h in /sys/class/hidraw/hidraw*/device/uevent; do
  if grep -q "2DC8" "$h" 2>/dev/null; then
    dev="/dev/$(basename "$(dirname "$(dirname "$h")")")"
    if getfacl "$dev" 2>/dev/null | grep -q "user:$(whoami):rw"; then
      echo "  [ok] $dev accessible"
      HIDRAW_OK=1
    else
      echo "  [FAIL] $dev still not accessible"
    fi
  fi
done
if [[ $HIDRAW_OK -eq 0 ]]; then
  echo "  [warn] No accessible 8BitDo hidraw devices found"
  echo "         Unplug/replug the controller, or logout/login"
fi

echo "[5/5] Controller detection check..."
if grep -q "8BitDo" /proc/bus/input/devices 2>/dev/null; then
  echo "  [ok] 8BitDo controller detected"
else
  echo "  [warn] Controller not found — make sure it's plugged in"
fi

echo
read -rp "Restart Steam now? [Y/n] " ans
if [[ "${ans,,}" != "n" ]]; then
  echo "[*] Killing Steam..."
  flatpak kill com.valvesoftware.Steam 2>/dev/null || true
  sleep 2
  echo "[*] Launching Steam..."
  flatpak run com.valvesoftware.Steam &>/dev/null &
  disown
  echo "[ok] Steam restarted"
fi

echo
echo "Done. Relaunch Tetris Effect — controller should now work in-game."
echo "If not: unplug controller, plug back in, then launch the game."
