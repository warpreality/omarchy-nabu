#!/bin/bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
KVER=7.0.9-0.sm8150.fc45.aarch64
K=/usr/src/kernels/$KVER
mkdir -p out
out=$PWD/out
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp iris/arch/arm64/boot/dts/qcom/sm8150-xiaomi-nabu-iris.dtsi "$tmp/iris.dtsi"
cp Image initrd stock.dtb "$tmp/"
stub=${STUB:-/usr/lib/systemd/boot/efi/linuxaa64.efi.stub}
cd "$tmp"
sha256sum -c <<'HASH'
a7ff689080f5c8a72697c6821a44c83543ed635b039b7ba9d0cb882a3e6585d0  Image
1c04914710a993133ed08b42b4b9416bac9c8a50055b3693493530c0f287b326  stock.dtb
HASH
patch -p1 < "$repo/patches/iris-dt.patch"
dtc -q -I dtb -O dts stock.dtb >stock.dts
gcc -E -P -x assembler-with-cpp -I "$K"/include -include dt-bindings/clock/qcom,gcc-sm8150.h -include dt-bindings/clock/qcom,videocc-sm8150.h -include dt-bindings/interrupt-controller/arm-gic.h -include dt-bindings/interconnect/qcom,sm8150.h -include dt-bindings/power/qcom,rpmhpd.h iris.dtsi >iris.pp
python3 "$repo/build/mkdt.py"
dtc -q -I dts -O dtb test.dts -o test.dtb
node=/soc@0/remoteproc@2400000
test "$(fdtget test.dtb "$node" compatible)" = qcom,sm8150-slpi-pas
fdtput -t s test.dtb "$node" status okay
fdtput -t s test.dtb "$node" firmware-name qcom/sm8150/Xiaomi/nabu/slpi_nb.mdt
printf 'root=PARTLABEL=linux rootfstype=ext4 rw rootwait console=tty0 loglevel=6 net.ifnames=0 systemd.gpt_auto=0 systemd.mask=serial-getty@ttyGS0.service rd.driver.pre=qnoc-sm8150,phy-qcom-qmp-ufs rd.retry=45\0' >cmdline
printf 'ID=archarm\nNAME="Omarchy A Nabu UFS"\nVERSION_ID=0.6.3\n' >osrel
test -s initrd
test "$(stat -c %s Image)" -le $((0x5000000-0x200000))
objcopy --add-section .osrel=osrel --change-section-vma .osrel=0x20000 \
 --add-section .cmdline=cmdline --change-section-vma .cmdline=0x30000 \
 --add-section .dtb=test.dtb --change-section-vma .dtb=0x40000 \
 --add-section .linux=Image --change-section-vma .linux=0x200000 \
 --add-section .initrd=initrd --change-section-vma .initrd=0x5000000 "$stub" sns.efi
for spec in dtb:test.dtb linux:Image initrd:initrd cmdline:cmdline osrel:osrel; do
  objcopy -O binary -j ".${spec%:*}" sns.efi check.bin
  cmp check.bin "${spec#*:}"
done
cp sns.efi "$out/"
