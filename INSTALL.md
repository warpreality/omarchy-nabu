# Установка на Xiaomi Pad 5 (nabu)

Понадобятся Linux ARM64 с правами root, свободные 30 ГиБ, adb/fastboot, USB, возможность загрузить recovery и доступ к сети. Команды рассчитаны на Bash. Сборку удобнее вести в отдельной ARM64 VM. Все каталоги входных данных создавайте **вне Git**. Выполняйте разделы по очереди, проверяя результат каждого шага.

> **Риск потери данных.** Разметка и форматирование userdata удаляют данные Android. Сохраните файлы, таблицы GPT, собственные boot-образы обоих слотов и резервные копии служебных разделов на отдельном диске. Проверьте возможность восстановления. Не блокируйте загрузчик с модифицированными разделами. Если модель, слоты или имена разделов отличаются, остановитесь.

## 1. Загрузчик и разметка

Проверьте `fastboot getvar product` (ожидается `nabu`), `fastboot getvar current-slot` и состояние разблокировки. Для чистого устройства используйте [инструкцию Pocketblue для nabu](https://github.com/pocketblue/dualboot/blob/main/docs/xiaomi-nabu.md) и [релиз dualboot](https://github.com/pocketblue/dualboot/releases/tag/2026-05-24). Это самостоятельный этап с TWRP, DBKP и rEFInd. Для воспроизводимого перехода сначала получите рабочую двойную загрузку по их руководству и проверьте Android. Владельцам готовой разметки повторять этот этап не нужно.

На тестовом устройстве `linux` — 32 ГиБ (34359738368 байт), `esp` — FAT 367788032 байт с меткой ESPNABU. Номера разделов могут различаться. В recovery проверьте `ls -l /dev/block/by-name`, `blkid` и размеры. Скопируйте содержимое ESP целиком. Руководство далее заменяет только Linux, добавляет один EFI-файл и меняет меню. Образы Fedora и Omarchy нельзя смешивать в одном корневом разделе.

## 2. Зависимости и исходники

На машине сборки нужны gcc, make, binutils с поддержкой AArch64 PE, git, patch, Python ≥3.11, zstd, dtc/fdtput, dracut, systemd-boot EFI stub, rpm2cpio, cpio, e2fsprogs, pkg-config, заголовки libva, Vulkan и зависимости сборки ядра. Выполните в корне клона.

```bash
set -euo pipefail
P=$PWD
bash tests/check.sh
mkdir -p ../nabu-build
cd ../nabu-build
B=$PWD
K=7.0.9-0.sm8150.fc45.aarch64
base=https://download.copr.fedorainfracloud.org/results/pocketblue/sm8150/fedora-45-aarch64/Packages/k
while read -r hash file; do curl -fL "$base/$file" -o "$file"; done < "$P/build/rpms.sha256"
sha256sum -c "$P/build/rpms.sha256"
mkdir rpm
for file in kernel-*"$K".rpm; do rpm2cpio "$file" | (cd rpm && cpio -idm --no-absolute-filenames); done

git clone --depth 1 -b v7.0.9 https://github.com/gregkh/linux.git linux
checkout() {
  git init -q "$1"
  git -C "$1" fetch --depth 1 "https://github.com/$2.git" "$3"
  git -C "$1" checkout --detach FETCH_HEAD
}
checkout video CFM880/nabu-iris db2a094f41249028d7c5d17f28caec3b7f86e2b4
checkout video618 CFM880/nabu-iris 247395eb80112fd1d72b5d0301c738214bb40ddf
checkout va CFM880/iris-vaapi e11d7e924425df6f3b26ce5ce16302bf4095ec5b
checkout packages pocketblue/packages 703d672e12a20c9c51b01be9d8e9b81f6110d082
ln -s video/kernel-overlay iris
ln -s video618/kernel-overlay clocks
git clone --depth 1 -b v0.5.0 https://github.com/linux-msm/hexagonrpc.git hex
```

Если старые RPM удалены из COPR, нужны архивные копии с теми же суммами. Другой kernel-devel несовместим. В отдельной VM поместите извлечённый каталог `rpm/usr/src/kernels/$K` в `/usr/src/kernels/$K`, а `rpm/lib/modules/$K` (либо `rpm/usr/lib/modules/$K`) в `/lib/modules/$K`. Не перезаписывайте установленные ядра. Задайте `M=/lib/modules/$K`. Проверьте наличие Module.symvers в каталоге разработки.

## 3. Ядро, UKI и видеодрайверы

```bash
cd "$B"
M=/lib/modules/$K
sudo depmod "$K"
cp "$M/dtb/qcom/sm8150-xiaomi-nabu.dtb" stock.dtb
# Фиксированные смещение и длина относятся только к проверенному RPM.
dd if="$M/vmlinuz" bs=1M iflag=skip_bytes,count_bytes skip=99504 count=16996647 status=none | zstd -d > Image
sudo dracut --no-hostonly --no-hostonly-cmdline --gzip --kver "$K" \
  --modules "base udev-rules rootfs-block fs-lib kernel-modules" \
  --add-drivers "qnoc-sm8150 phy-qcom-qmp-ufs smem qcom_aoss llcc-qcom qcom_spmi-regulator smp2p" "$B/initrd"
sudo chown "$(id -u):$(id -g)" initrd
"$P/build/modules.sh"
"$P/build/uki.sh"
make -C va
make -C va check
cp va/build/vpu_drv_video.so out/
gcc -O2 -Ihex/include -o out/hexagonrpcd hex/hexagonrpcd/*.c hex/libhexagonrpc/*.c
```

Если stub лежит в другом месте, задайте абсолютный путь через `STUB`. Скрипт проверяет SHA-256 исходных Image и DTB, включает Iris и SLPI, сравнивает секции UKI после упаковки. В `out/` должны быть sns.efi, fastrpc.ko, module.id, hexagonrpcd, videocc-sm8150.ko, qcom-iris.ko и vpu_drv_video.so. Устанавливайте module.id и fastrpc.ko из одной сборки.

## 4. Корневая система

Скачайте arm64-файлы [Omarchy A v0.6.3](https://github.com/OrchardLinux/omarchy-a/releases/tag/v0.6.3). Восстановление привязано к этой карте блоков. Скрипт создаёт новый файл, отказываясь писать поверх существующего.

```bash
cd "$B"
for file in root.blocks.zst root.map.json; do
  curl -fL "https://github.com/OrchardLinux/omarchy-a/releases/download/v0.6.3/$file" -o "$file"
done
python3 "$P/build/restore.py"
e2fsck -fn omarchy.raw
truncate -s 12G omarchy.raw
resize2fs omarchy.raw
R=$B/root
mkdir "$R"
sudo mount -o loop omarchy.raw "$R"
mountpoint -q "$R"
sudo install -d "$R/usr/lib/modules"
sudo cp -a "$M" "$R/usr/lib/modules/"
sudo depmod -b "$R" "$K"
sudo cp -a --no-preserve=ownership "$P/rootfs/." "$R/"
sudo install -m644 out/{fastrpc.ko,module.id} "$R/var/lib/nabu-sensors/"
sudo install -m755 out/hexagonrpcd "$R/var/lib/nabu-sensors/"
sudo install -m644 out/{videocc-sm8150.ko,qcom-iris.ko,vpu_drv_video.so} "$R/opt/nabu-vpu/"
sudo patch -d "$R" -p1 < "$P/patches/rotation-lock.patch"
H=$R/home/tablet
sudo patch -d "$H" -p1 < "$P/patches/gestures.patch"
sudo cp -a "$P/desktop/." "$H/"
sudo chown -R 1000:1000 "$H/.local" "$H/.config"
sudo sed -i 's|^command = "/usr/libexec/arch-ipad-login-session"$|command = "/home/tablet/.local/bin/nabu-login"|' "$R/etc/greetd/config.toml"
grep nabu-login "$R/etc/greetd/config.toml"
```

## 5. Прошивки и калибровка

Используйте только файлы своего планшета или легально полученные пакеты для nabu. Firmware не входит в Git. До первой загрузки заполните следующие пути внутри образа.

* По [рецепту Pocketblue](https://github.com/pocketblue/packages/blob/703d672e12a20c9c51b01be9d8e9b81f6110d082/sm8150/xiaomi-nabu-firmware/xiaomi-nabu-firmware.spec) установите прошивки nabu в `/usr/lib/firmware`. Нужны qcom/a630_sqe.fw, qcom/a640_gmu.bin, cirrus/cs35l41*, novatek/novatek_nt36523_fw.bin и каталог `qcom/sm8150/Xiaomi/nabu` с adsp.mbn, cdsp.mbn, modem.mbn, modemuw.jsn, a640_zap.mbn, venus.mbn и wlanmdsp.mbn. Скопируйте a640_zap.mbn также в qcom/sm8150/. Для Wi-Fi и Bluetooth нужны ath10k/WCN3990/hw1.0, qca и wireless-regdb.
* В recovery смонтируйте **только для чтения** modem и dsp активного слота, а также persist. Для ext4 используйте `ro,noload`. Скопируйте на машину сборки `image/slpi_nb.mdt` и все `image/slpi_nb.b00…b20` в `$B/private/slpi/`, дерево `sdsp` в `$B/private/sdsp`, содержимое `persist/sensors/registry/registry` в `$B/private/registry`. Проверьте, что нет символических ссылок за пределы этих каталогов. Не переносите калибровку между устройствами.
* Для связи с DSP установите ARM64-сборки [rmtfs](https://github.com/linux-msm/rmtfs), [tqftpserv](https://github.com/linux-msm/tqftpserv) и libqrtr.so.1 из [qrtr](https://github.com/linux-msm/qrtr) в `$R/usr/local/lib/nabu/`. Проверьте права исполнения и зависимости.

```bash
cd "$B"
F=$R/usr/lib/firmware/qcom/sm8150/Xiaomi/nabu
test -s "$F/adsp.mbn"
sudo install -m644 private/slpi/slpi_nb.{mdt,b{00..20}} "$F/"
S=$R/var/lib/nabu-sensors/rpc
sudo mkdir -p "$S/dsp" "$S/sensors/config"
sudo cp -R private/sdsp "$S/dsp/"
sudo cp -R private/registry "$S/sensors/"
A=$R/usr/share/alsa/ucm2
sudo install -Dm644 packages/sm8150/alsa-ucm-conf-sm8150/HiFi.conf "$A/Xiaomi/nabu/HiFi.conf"
sudo install -Dm644 packages/sm8150/alsa-ucm-conf-sm8150/sm8150.conf "$A/conf.d/sm8150/sm8150.conf"
sudo patch -d "$R" -p1 < "$P/patches/audio.patch"
```

## 6. Вход, SSH и службы

На **чистом** образе создайте отдельный пароль пользователя tablet и шестизначный PIN. Не используйте чужой /etc/shadow. PAM ограничивает попытки входа. Приложенный необязательный `patches/optional-pin4.patch` воспроизводит вариант с четырьмя цифрами. Он уменьшает число комбинаций. Если он нужен, примените его к корню после копирования pin-check и замените проверку длины на четыре цифры. Для действующей установки не заменяйте существующие настройки входа.

```bash
mountpoint -q "$R"
sudo install -Dm755 "$P/firstboot/pin-check" "$R/usr/lib/orchard/pin-check"
for pam in greetd omarchy-lock-password; do
  sudo install -m644 "$P/firstboot/pin.pam" "$R/etc/pam.d/$pam"
done
sudo install -d -m700 -o1000 -g1000 "$R/var/lib/orchard/pin-tally"
sudo install -m600 -o1000 -g1000 /dev/null "$R/var/lib/orchard/pin-tally/tablet"
sudo chroot "$R" passwd tablet
read -rsp 'Новый PIN (6 цифр) ' pin; echo
[[ $pin =~ ^[0-9]{6}$ ]] || exit 1
sudo install -m640 -o0 -g1000 /dev/null "$R/etc/orchard/pin"
printf 'tablet:%s\n' "$(printf '%s' "$pin" | openssl passwd -6 -stdin)" | sudo tee "$R/etc/orchard/pin" >/dev/null
unset pin
sudo install -d -o1000 -g1000 -m700 "$H/.ssh"
sudo install -o1000 -g1000 -m600 "$HOME/.ssh/id_ed25519.pub" "$H/.ssh/authorized_keys"
sudo systemctl --root="$R" enable nabu-usb nabu-rmtfs nabu-tqftpserv nabu-vpu orchard-usb-network orchard-ssh
sudo systemctl --root="$R" mask sdsprpcd.service
```

Используйте только свой публичный SSH-ключ. Dropbear принимает ключи на всех интерфейсах, включая Wi-Fi. Уберите orchard-ssh из списка и отключите через `systemctl --root="$R" disable orchard-ssh`, если отладка не нужна.

Перед запуском SLPI установите в целевой системе пакеты `fastrpc libssc iio-sensor-proxy acl wlr-randr python` и их зависимости. На ARM64 используйте `sudo arch-chroot "$R"` из arch-install-scripts с настроенной сетью и проверкой подписей pacman. Для новой системы сначала инициализируйте ключи дистрибутива штатным способом. Если это невозможно в chroot, выполните установку после первой загрузки по SSH, затем перезагрузитесь. Сверяйте конфиги после обновления пакета omarchy-a. Проверены fastrpc 1.0.10-2, libssc 0.4.4-1, omarchy-a 0.6.3-4 и labwc 0.20.2-30.

Внутри целевой системы от root выполните следующие команды.

```bash
systemd-sysusers /usr/lib/sysusers.d/fastrpc.conf
chown -R root:fastrpc /var/lib/nabu-sensors/rpc
chmod -R u=rwX,g=rX,o= /var/lib/nabu-sensors/rpc
```

Выйдите из chroot. Службу nabu-sensors запускает udev при появлении SDSP. Штатный sdsprpcd должен оставаться замаскированным. Исправление FastRPC применяется через modprobe только к указанному ядру и включённому узлу SLPI. Не помещайте штатный fastrpc в initramfs.

## 7. Запись и первый старт

Размонтируйте все вложенные точки chroot. На машине сборки выполните `sync`, `sudo umount "$R"` и `e2fsck -fn "$B/omarchy.raw"`. Продолжайте только при чистой проверке. Для записи через fastboot нужен несмонтированный целевой раздел linux, размером не меньше образа. Сначала сверьте устройство, имя раздела и резервные копии.

```bash
fastboot devices
fastboot getvar product
fastboot getvar partition-size:linux
# Уничтожает прежнюю файловую систему linux.
fastboot flash linux "$B/omarchy.raw"
```

Если загрузчик не разрешает запись или не сообщает размер, остановитесь и проверьте разметку в recovery. Для использования оставшегося места на 32 ГиБ выполните в recovery на размонтированном разделе `e2fsck -f /dev/block/by-name/linux`, затем при успешной проверке `resize2fs /dev/block/by-name/linux`. Не запускайте эти команды на userdata.

В recovery смонтируйте **существующий** ESP и проверьте, где реально находятся `EFI/BOOT/refind.conf` и `EFI/android/Reboot2Android.efi`. Сохраните прежний конфиг и рабочий EFI-образ вне планшета. Пример для точки /mnt/esp при уже смонтированном ESP.

```bash
adb shell 'ls -l /mnt/esp/EFI/BOOT/refind.conf /mnt/esp/EFI/android/Reboot2Android.efi; df -h /mnt/esp'
adb pull /mnt/esp/EFI/BOOT/refind.conf refind.before
adb shell 'mkdir -p /mnt/esp/EFI/Omarchy'
adb push out/sns.efi /mnt/esp/EFI/Omarchy/sns.efi
sha256sum out/sns.efi
adb shell sha256sum /mnt/esp/EFI/Omarchy/sns.efi
```

Сравните суммы. Если путь уже занят, предварительно сохраните старый файл. Для пробной загрузки добавьте только блок `menuentry "Omarchy"` из [шаблона](boot/refind.conf) в копию своего рабочего конфига под уникальным названием. Сохраните прежний пункт по умолчанию. Загрузите конфиг через adb push, выполните sync и размонтируйте ESP. После удачного запуска можно установить шаблон целиком, если совпадают пути, используется ручное сканирование и нужны только Android и Omarchy. Таймер — 12 секунд. Не перезаписывайте загрузчик Android файлом sns.efi.

## 8. GPU и Brave

Для отдельного стека графики извлеките доверенные пакеты ARM64 Mesa (проверена Arch 26.3.3) и libsensors.so.5 со всеми ссылками в `/home/tablet/.local/opt/nabu-gpu/usr/lib`. Проверьте подкаталоги dri и gbm, наличие msm_dri.so и зависимости через ldd. Не заменяйте системную Mesa. Выполните в графической сессии `~/.local/bin/nabu-labwc --test`. Ожидается `GPU-PROBE PASS renderer=FD640`. При неудаче обёртка оставит штатный запуск. Для принудительного отката создайте `~/.config/labwc/software-only` и войдите заново.

Для Brave установите ARM64-сборку с командой /usr/bin/brave. Проверьте, что пакет читает ~/.config/brave-flags.conf. Под пользователем tablet скопируйте его desktop-файл в ~/.local/share/applications с исходным именем. В каждой строке Exec замените только путь к исполняемому файлу на `/home/tablet/.local/bin/brave`, сохраните аргументы и выполните `update-desktop-database ~/.local/share/applications`. Закройте все окна Brave перед проверкой. Обёртка включает VA-API только при наличии декодера и доступа к DMA heap. Песочница остаётся включённой.

## 9. Проверка и восстановление

Подключитесь по USB через `ssh tablet@172.16.42.1` или используйте терминал планшета.

```bash
uname -r
systemctl is-active nabu-vpu nabu-sensors nabu-usb
systemctl --user is-active nabu-rotate
sha256sum -c /var/lib/nabu-sensors/module.id
journalctl -k -b | grep -E 'Nabu SLPI|0x5a1|fatal error received'
timeout 4 ssccli --sensor accelerometer | head
omarchy-rotation-lock status
wlr-randr
LIBVA_DRIVER_NAME=vpu LIBVA_DRIVERS_PATH=/opt/nabu-vpu VPU_VAAPI_STATS=1 \
  ffmpeg -hwaccel vaapi -hwaccel_output_format vaapi -vaapi_device /dev/dri/renderD128 \
  -i sample-h264.mp4 -an -vf 'hwdownload,format=nv12' -f null -
```

Используйте свой тестовый файл. Ищите ненулевой capture и fallback=0. В Brave проверьте декодер активного ролика в brave://media-internals. Поверните планшет во все стороны, проверьте касания, блокировку Rotation и повторный запуск с холодного старта. Перед проверкой звука уменьшите громкость.

При сбое выбирайте прежний EFI-пункт либо Android. В recovery можно вернуть сохранённые EFI-файлы и refind.before. Для отключения порта датчиков верните UKI без SLPI и уберите из корня Linux `etc/modprobe.d/nabu-sensors.conf` и `etc/udev/rules.d/85-nabu-sensors.rules`. Не вызывайте rmmod fastrpc. Для отката содержимого linux восстановите собственную резервную копию. Сохраняйте образы, калибровку и ключи вне публичного репозитория.
