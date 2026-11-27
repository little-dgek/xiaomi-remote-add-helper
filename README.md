# Force-pair a Xiaomi Bluetooth remote with a Mi Box S over ADB

[English](README.md) · [Русский](README.ru.md)

A Mi Box S 4K (`MDZ-22-AB`, model string `MiTV-AYFR0`, Android TV 11) would not pair a **"Mijia / 小米蓝牙语音遥控器" Bluetooth voice remote**
(`VID 0x2717`, `PID 0x32B8`) from *Settings → Remotes & accessories → Add accessory*. This repo documents how it was diagnosed
and the small tool that finally paired it by calling `BluetoothDevice.createBond()` over ADB.

> **Status:** worked on one box and one remote. This is a field report, not an official Xiaomi procedure.
> It does not root the box, change any firmware, or touch the bootloader.

## Symptoms

- The "Add accessory" screen stayed open, the remote never appeared, nothing was paired.
- The box has a normal Bluetooth stack: it scans and sees dozens of other devices.
- A remote with no LED gives no feedback on whether it is in pairing mode.

## How it was diagnosed

1. **Reach the box.** Ping works; open ports `5555` (ADB), `6466/6467` (Android TV Remote), `8008/8009` (Cast).
   `adb connect <ip>:5555`. If it says `No route to host` or `error: closed`, run `adb kill-server` and retry.
2. **Read the Bluetooth state:** `adb shell dumpsys bluetooth_manager` (look at `Bonded devices` and `Discovering`),
   and `adb shell logcat | grep -iE "MIBT|BOND|HidHost|uhid"`.
   The Mi service logs as `MIBT.*`. Its scan filter is visible in the dump: `DeviceName=Xiaomi RC` + HID service `0x1812`.
3. **See what the remote really advertises, from a Mac.** `tools/ble-watch.swift` (CoreBluetooth) prints devices advertising
   the HID service. The remote showed up at about −33 dBm as `MI RC` / `小米蓝牙语音遥控器`, **not** `Xiaomi RC`.
   `system_profiler SPBluetoothDataType` on the Mac confirmed `VID 0x2717 / PID 0x32B8` (the remote that had paired earlier was `PID 0x32B9`).
4. **Wrong theory (corrected):** at first I assumed the box ignored the remote because of its name. Later,
   `/vendor/etc/bluetooth/bt_rc_name.conf` showed the name **is** whitelisted (`MI RC`, `小米蓝牙语音遥控器`, `Xiaomi RC`, …).
   The real cause of the failed pairing flow is not proven; direct bonding below worked.
5. **The stock pairing screens don't help.** `BluetoothDevicePickerActivity` is disabled
   (`Bluetooth sharing not supported on this device`). So bond directly.

## The fix: bond by address from the ADB shell

The ADB shell user has `net_bt_admin`, enough to call `createBond` through reflection (the `int transport` overload is hidden API).

```bash
# Android SDK + JDK on the computer
SDK=~/Library/Android/sdk
javac --release 8 -cp $SDK/platforms/android-36/android.jar -d out tools/Bond.java
$SDK/build-tools/<version>/d8 --min-api 30 --lib $SDK/platforms/android-36/android.jar --output . out/Bond.class

adb push classes.dex /data/local/tmp/bond.dex
# 1) put the remote next to the box, 2) forget it on any other host (a BLE remote talks to one host),
# 3) run this and PRESS BUTTONS ON THE REMOTE for ~30 s:
adb shell 'CLASSPATH=/data/local/tmp/bond.dex app_process /system/bin Bond AA:BB:CC:DD:EE:FF'
adb shell rm /data/local/tmp/bond.dex
```

Output on success: `createBond=true`, `bond=11` (bonding), then `bond=12` (bonded). Without pressing keys the first attempt
timed out (`bond=10` after 30 s); the second attempt, with key presses, bonded in about 2 seconds.
The box then logged `MIBT.RcGuideView: doSuccess`, and an input device named after the remote appeared in `dumpsys input`.

Remote address: find it with the BLE watcher, or in `dumpsys bluetooth_manager` after a scan.

## Firmware update of the remote

After pairing, the box tries to update the remote after 20 s:
`MIBT.RcUpdateStateMachine: firmware didn't exist at /vendor/etc/bluetooth/Vendor_2717_Product_32b8_Attribute_a6_Update.bin`.
The box ships images only for `Product_32b9`, so nothing is flashed and the remote keeps its firmware (here `10.4.1.8`).
**Don't** rename/patch a `32b9` image to `32b8`: it is a different hardware variant, `/vendor` is read-only without root,
and a bad flash can brick the remote.

## Tools

| File | What it does |
|---|---|
| `tools/Bond.java` | calls `createBond(<address>, TRANSPORT_LE)` on the box and prints the bond state for 30 s |
| `tools/ble-watch.swift` | macOS BLE scanner that prints HID devices and name changes (build with the embedded `Info.plist`) |

Mac notes: macOS kills Bluetooth apps that lack `NSBluetoothAlwaysUsageDescription`, so `ble-watch.swift` is linked with an embedded
`tools/Info.plist` (`-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tools/Info.plist`) and needs to be launched from an app that
has Bluetooth permission (e.g. Terminal.app) rather than from a sandboxed process.

## Caveats

- Tested on one Mi Box S and one remote, Nov 2026. Behaviour may differ on other firmware.
- A China-market remote on a global box is outside Xiaomi's documented compatibility.
- ADB over network stays open without authentication on some Mi Box builds. Turn it off when you are done.
- No warranty. Use at your own risk.
