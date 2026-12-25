#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for f in build/*.sh rootfs/opt/nabu-vpu/start desktop/.local/bin/{nabu-login,nabu-labwc,nabu-back}; do bash -n "$f"; done
for f in desktop/.config/labwc/autostart desktop/.local/bin/brave desktop/.local/opt/nabu-keyboard/trials/* firstboot/pin-check rootfs/usr/libexec/nabu-usb rootfs/var/lib/nabu-sensors/load-sensors; do sh -n "$f"; done
python3 desktop/.local/bin/nabu-rotate --test
python3 - <<'PY'
import ast
from pathlib import Path
for p in Path("build").glob("*.py"):
    ast.parse(p.read_text())
conf = Path("boot/refind.conf").read_text()
assert conf.count('menuentry "') == 2 and 'default_selection "Omarchy"' in conf
assert 'loader /EFI/Omarchy/sns.efi' in conf
assert 'nabu-rotate.service' in Path('patches/rotation-lock.patch').read_text()
PY
for p in patches/*.patch; do git apply --stat "$p" >/dev/null; done
