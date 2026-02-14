# 8BitDo Ultimate 2 — Linux / Steam Flatpak / Proton Fix

The 8BitDo Ultimate 2 Wireless Controller (VID `2dc8`, PID `310b`) is detected by Linux but doesn't work in Proton games when running Steam as a Flatpak.

## The Problem

Two missing device permissions prevent the controller from working in games:

1. **`/dev/uinput`** — Steam Input needs write access to create virtual gamepads. Inside the Flatpak sandbox this device is owned by `nfsnobody` with mode `600`.
2. **`/dev/hidraw*`** — Proton's `winebus` driver reads controller input via hidraw, **not** `/dev/input/js*`. The 8BitDo's hidraw devices default to `crw------- root root`, so Wine's XInput layer registers the device but receives zero input data.

Steam sees the controller. The kernel sees it. `lsusb` shows it. But the game gets nothing.

## The Fix

A udev rule that adds `TAG+="uaccess"` to both `uinput` and all 8BitDo hidraw devices. This grants the active console user read/write access via systemd-logind ACLs — the same mechanism Linux already uses for keyboards and mice.

### Quick Install

```bash
chmod +x fix.sh
./fix.sh
```

### Manual Install

```bash
sudo cp 99-8bitdo-controller.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
sudo udevadm trigger /dev/uinput
# unplug and replug the controller
```

## Tested On

- Ubuntu 25.10 (kernel 6.17.0-14-generic)
- Steam Flatpak (`com.valvesoftware.Steam`)
- Proton Hotfix
- Tetris Effect: Connected (appid 1003590)
- 8BitDo Ultimate 2 Wireless Controller (USB, Xbox mode)

## How to Verify

After running the fix:

```
$ getfacl /dev/uinput
user:<you>:rw-

$ getfacl /dev/hidraw5   # (your 8BitDo hidraw device)
user:<you>:rw-
```

Both should show `rw-` for your user. If not, unplug/replug the controller or logout/login.

## Why xpad Isn't Enough

The `xpad` kernel module claims the controller and creates `/dev/input/js1`, but Proton doesn't read from the joystick API. Proton's Wine uses `winebus` which talks directly to hidraw. The xpad device is a red herring — hidraw access is what matters.
