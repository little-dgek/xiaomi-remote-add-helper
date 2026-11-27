# Force-pair a Xiaomi Bluetooth remote with a Mi Box S over ADB

[English](README.md) · [Русский](README.ru.md)

A Mi Box S 4K (`MDZ-22-AB`, model string `MiTV-AYFR0`, Android TV 11) would not pair a **"Mijia / 小米蓝牙语音遥控器" Bluetooth voice remote**
(`VID 0x2717`, `PID 0x32B8`) from *Settings → Remotes & accessories → Add accessory*. This repo documents how it was diagnosed
and the small tool that finally paired it by calling `BluetoothDevice.createBond()` over ADB.

> **Status:** worked on one box and one remote. This is a field report, not an official Xiaomi procedure.
> It does not root the box, change any firmware, or touch the bootloader.

**Is this your problem?** Mi Box S remote won't pair · "Add accessory" finds nothing · Xiaomi RC not found · Mijia / Mi TV Bluetooth voice remote
(`XMRM-006`, `XMRM-00A`, `XMRM-002`, `RC001`, `RC003`, `小米蓝牙语音遥控器`, `MI RC`) not connecting to Mi Box S / Android TV ·
`Bluetooth sharing not supported on this device` · `MIBT.RcService` · `firmware didn't exist` ·
remote stopped pairing after being unpaired. **Jump to [Step by step](#step-by-step).**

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

### Step by step

**What you need:** a computer on the same network as the box, `adb` (Android platform-tools), a JDK 8+ (`javac`), and an Android SDK
with one platform and build-tools (`sdkmanager "platforms;android-34" "build-tools;34.0.0"`). Steps 5 and 6 use a Mac; on other systems find the remote's address any other way you like.

1. **Turn on ADB on the box:** Settings → Device Preferences → About → tap *Build* 7 times; then Settings → Device Preferences → Developer options → enable *USB debugging* (and *ADB over network* / network debugging if present).
   Note the box's IP address (Settings → Network).
2. **Connect:** `adb connect <box-ip>:5555`. If the box shows an "Allow USB debugging?" prompt, accept it (needs a working remote, or the Google TV phone app / a USB mouse).
   Check with `adb devices` (state must be `device`).
3. **Build the helper (once):** `./tools/build.sh` creates `tools/bond.dex`. Set `ANDROID_HOME` if your SDK is not in the default location.
4. **Put it on the box:** `adb push tools/bond.dex /data/local/tmp/bond.dex`
5. **Find the remote's Bluetooth address** (format `AA:BB:CC:DD:EE:FF`). macOS hides it from apps, so use one of these:
   - **Mac:** pair the remote with the Mac (System Settings → Bluetooth, hold the pairing buttons if it does not show), run
     `system_profiler SPBluetoothDataType | grep -A6 "<remote name>"` and copy `Address`. Then click *Forget* in Bluetooth settings, so the remote is free again.
   - **Android phone:** the free *nRF Connect* app lists nearby devices with their MAC addresses; look for `MI RC` / `小米蓝牙语音遥控器`.
   - Optional sanity check (Mac): `./tools/build-ble-watch.sh` then `tail -f tools/ble-watch.txt` shows whether the remote is advertising at all and under which name (it prints an ID prefix, not the address).
6. **Bond.** Put the remote 10–20 cm from the box. Run (replace the address):
   ```bash
   adb shell 'CLASSPATH=/data/local/tmp/bond.dex app_process /system/bin Bond AA:BB:CC:DD:EE:FF'
   ```
   **While it runs (about 30 s), press the remote's buttons repeatedly** (Home, OK, Back). Without key presses the first attempt timed out.
7. **Check the result:** `bond=12` in the output means bonded. The remote should now control the box. If it stays at `bond=11` and ends with `bond=10`, repeat step 6 and press buttons right away.
8. **Clean up:** `adb shell rm /data/local/tmp/bond.dex`, and turn network ADB off.

Output on success: `createBond=true`, `bond=11` (bonding), then `bond=12` (bonded). Without pressing keys the first attempt
timed out (`bond=10` after 30 s); the second attempt, with key presses, bonded in about 2 seconds.
The box then logged `MIBT.RcGuideView: doSuccess`, and an input device named after the remote appeared in `dumpsys input`.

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
| `tools/build.sh` | builds `Bond.java` into `tools/bond.dex` (auto-detects the Android SDK, platform and build-tools) |
| `tools/ble-watch.swift` | macOS BLE scanner that prints HID devices and name changes (build with the embedded `Info.plist`) |
| `tools/build-ble-watch.sh` | macOS: builds the scanner and runs it in Terminal.app for 150 s, output in `tools/ble-watch.txt` |

Mac notes: macOS kills Bluetooth apps that lack `NSBluetoothAlwaysUsageDescription`, so `ble-watch.swift` is linked with an embedded
`tools/Info.plist` (`-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tools/Info.plist`) and needs to be launched from an app that
has Bluetooth permission (e.g. Terminal.app) rather than from a sandboxed process.

## Caveats

- Tested on one Mi Box S and one remote, Nov 2026. Behaviour may differ on other firmware.
- A China-market remote on a global box is outside Xiaomi's documented compatibility.
- ADB over network stays open without authentication on some Mi Box builds. Turn it off when you are done.
- No warranty. Use at your own risk.
