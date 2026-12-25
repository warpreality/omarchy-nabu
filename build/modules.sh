#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
k=/usr/src/kernels/7.0.9-0.sm8150.fc45.aarch64
test -s "$k/Module.symvers"
echo 'c3297c31de86f5818da4248c2d661cd24c12facea5d9cef9683f9d42e998e5ae  linux/drivers/misc/fastrpc.c' | sha256sum -c -
mkdir -p out
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R linux/drivers/media/platform/qcom/iris "$tmp/iris"
cp -R iris/drivers/media/platform/qcom/iris/. "$tmp/iris/"
cp linux/drivers/misc/fastrpc.c "$tmp/"
patch -d "$tmp" -p3 < "$repo/patches/fastrpc-slpi.patch"
echo 'obj-m := fastrpc.o' > "$tmp/Makefile"
mkdir "$tmp/clk"
cp clocks/drivers/clk/qcom/videocc-sm8150.c "$tmp/clk/"
cp linux/drivers/clk/qcom/*.h "$tmp/clk/"
echo 'obj-m := videocc-sm8150.o' > "$tmp/clk/Makefile"
for dir in "$tmp" "$tmp/clk" "$tmp/iris"; do
  make -C "$k" M="$dir" CONFIG_VIDEO_QCOM_IRIS=m -j4 modules
done
cp "$tmp/fastrpc.ko" "$tmp/clk/videocc-sm8150.ko" "$tmp/iris/qcom-iris.ko" out/
objcopy --dump-section .note.gnu.build-id="$tmp/id" out/fastrpc.ko "$tmp/check.ko"
test -s "$tmp/id"
printf '%s  /sys/module/fastrpc/notes/.note.gnu.build-id\n' "$(sha256sum "$tmp/id" | cut -d' ' -f1)" >out/module.id
