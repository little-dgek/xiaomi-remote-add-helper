# Принудительное сопряжение Bluetooth-пульта Xiaomi с Mi Box S через ADB

[English](README.md) · [Русский](README.ru.md)

Приставка Mi Box S 4K (`MDZ-22-AB`, модель `MiTV-AYFR0`, Android TV 11) не сопрягала **Bluetooth-пульт «Mijia / 小米蓝牙语音遥控器»**
(`VID 0x2717`, `PID 0x32B8`) через *Настройки → Пульты и аксессуары → Добавить устройство*. Здесь описано, как искали причину,
и маленький инструмент, который в итоге привязал пульт вызовом `BluetoothDevice.createBond()` через ADB.

> **Статус:** сработало на одной приставке и одном пульте. Это полевой отчёт, а не официальная процедура Xiaomi.
> Root не нужен, прошивку и загрузчик не трогаем.

## Симптомы

- Экран «Добавить аксессуар» открыт, пульт не появляется, сопряжение не происходит.
- Bluetooth на приставке исправен: она сканирует и видит десятки чужих устройств.
- У пульта нет светодиода, поэтому по нему не понять, вошёл ли он в режим сопряжения.

## Как искали причину

1. **Доступ к приставке.** Пинг проходит; открыты порты `5555` (ADB), `6466/6467` (Android TV Remote), `8008/8009` (Cast).
   `adb connect <ip>:5555`. Если `No route to host` или `error: closed`, выполните `adb kill-server` и повторите.
2. **Состояние Bluetooth:** `adb shell dumpsys bluetooth_manager` (смотрим `Bonded devices` и `Discovering`),
   `adb shell logcat | grep -iE "MIBT|BOND|HidHost|uhid"`. Служба Mi пишет в лог как `MIBT.*`.
   Её фильтр виден в дампе: `DeviceName=Xiaomi RC` + HID-сервис `0x1812`.
3. **Что пульт на самом деле рекламирует (с Mac).** `tools/ble-watch.swift` (CoreBluetooth) выводит устройства с HID-сервисом.
   Пульт был виден около −33 dBm под именами `MI RC` / `小米蓝牙语音遥控器`, а **не** `Xiaomi RC`.
   `system_profiler SPBluetoothDataType` на Mac подтвердил `VID 0x2717 / PID 0x32B8` (пульт, который привязывался раньше, имел `PID 0x32B9`).
4. **Неверная гипотеза (исправлено):** сначала я думал, что приставка игнорирует пульт из-за имени. Потом
   `/vendor/etc/bluetooth/bt_rc_name.conf` показал, что имя **в белом списке** (`MI RC`, `小米蓝牙语音遥控器`, `Xiaomi RC` и др.).
   Настоящая причина сбоя штатного сопряжения не доказана; прямая привязка (ниже) сработала.
5. **Штатные экраны не помогают.** `BluetoothDevicePickerActivity` отключён
   (`Bluetooth sharing not supported on this device`). Поэтому привязываем напрямую.

## Решение: привязка по адресу из оболочки ADB

У пользователя оболочки ADB есть группа `net_bt_admin`, этого хватает для вызова `createBond` через рефлексию (перегрузка с `int transport` — скрытый API).

```bash
# Android SDK и JDK на компьютере
SDK=~/Library/Android/sdk
javac --release 8 -cp $SDK/platforms/android-36/android.jar -d out tools/Bond.java
$SDK/build-tools/<версия>/d8 --min-api 30 --lib $SDK/platforms/android-36/android.jar --output . out/Bond.class

adb push classes.dex /data/local/tmp/bond.dex
# 1) положите пульт рядом с приставкой, 2) забудьте его на других устройствах (BLE-пульт работает с одним хостом),
# 3) запустите команду и ~30 секунд НАЖИМАЙТЕ КНОПКИ НА ПУЛЬТЕ:
adb shell 'CLASSPATH=/data/local/tmp/bond.dex app_process /system/bin Bond AA:BB:CC:DD:EE:FF'
adb shell rm /data/local/tmp/bond.dex
```

Успешный вывод: `createBond=true`, `bond=11` (идёт привязка), затем `bond=12` (привязан). Без нажатий кнопок первая попытка
завершилась по таймауту (`bond=10` через 30 с); вторая, с нажатиями, привязала пульт примерно за 2 секунды.
После этого приставка вывела `MIBT.RcGuideView: doSuccess`, а в `dumpsys input` появилось устройство ввода с именем пульта.

Адрес пульта: через BLE-сканер или в `dumpsys bluetooth_manager` после сканирования.

## Обновление прошивки пульта

После сопряжения приставка через 20 с пытается обновить пульт:
`MIBT.RcUpdateStateMachine: firmware didn't exist at /vendor/etc/bluetooth/Vendor_2717_Product_32b8_Attribute_a6_Update.bin`.
В приставке есть образы только для `Product_32b9`, поэтому ничего не прошивается, и пульт остаётся на своей прошивке (здесь `10.4.1.8`).
**Не** переименовывайте и не патчьте образ `32b9` под `32b8`: это другая аппаратная версия, `/vendor` доступен только на чтение без root,
а неудачная прошивка может «убить» пульт.

## Инструменты

| Файл | Что делает |
|---|---|
| `tools/Bond.java` | вызывает `createBond(<адрес>, TRANSPORT_LE)` на приставке и 30 с печатает состояние привязки |
| `tools/ble-watch.swift` | BLE-сканер для macOS: выводит HID-устройства и смену имён (собирается со встроенным `Info.plist`) |

Заметки про Mac: macOS завершает Bluetooth-приложения без `NSBluetoothAlwaysUsageDescription`, поэтому `ble-watch.swift` собирается со встроенным
`tools/Info.plist` (`-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tools/Info.plist`) и запускается из приложения с разрешением на Bluetooth
(например, Terminal.app), а не из изолированного процесса.

## Ограничения

- Проверено на одной Mi Box S и одном пульте, ноябрь 2026. На другой прошивке всё может отличаться.
- Китайский пульт на глобальной приставке выходит за рамки заявленной совместимости Xiaomi.
- ADB по сети на некоторых сборках Mi Box остаётся открытым без аутентификации. Отключите его, когда закончите.
- Без гарантий. Используйте на свой риск.
