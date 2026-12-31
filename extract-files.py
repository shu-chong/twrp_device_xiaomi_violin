#!/usr/bin/env python3
"""Copy the files listed in recovery-files.txt out of a violin firmware dump.

usage: extract-files.py <unpacked-rom-dir>

<unpacked-rom-dir> is a MIO-KITCHEN style unpacked OTA, i.e. a directory
holding vendor/, odm/, system/system/, ... Plain lines in recovery-files.txt
go to recovery/root/<path>. Only the listed paths are written; the hand
written files in the same trees (init rc, setup scripts, twrp.flags, the
combined VINTF manifest) are deliberately left alone.

One fixup is applied afterwards:
  * vendor/etc/ueventd.rc gets a firmware_directories line covering the
    odm/vendor firmware paths (the stock file has none).

A SHA-1 of every copied file is written to recovery-files.sha1.
"""
import hashlib
import shutil
import sys
from pathlib import Path

tree = Path(__file__).resolve().parent
root = tree / "recovery" / "root"
if len(sys.argv) != 2:
    sys.exit("usage: extract-files.py <unpacked-rom-dir>")
dump = Path(sys.argv[1]).resolve()
if not dump.is_dir():
    sys.exit(f"not a directory: {dump}")

# A few files live at a different path in an unpacked OTA than in the ramdisk.
SOURCE_OVERRIDES = {
    "system/etc/task_profiles.json": "system/system/etc/task_profiles.json",
    "system/bin/hw/android.hardware.boot-service.xring.recovery":
        "recovery/ramdisk/system/bin/hw/android.hardware.boot-service.xring.recovery",
    "system/lib64/android.hardware.boot@1.0.so":
        "recovery/ramdisk/system/lib64/android.hardware.boot@1.0.so",
    "system/lib64/android.hardware.boot@1.1.so":
        "recovery/ramdisk/system/lib64/android.hardware.boot@1.1.so",
    "system/lib64/android.hardware.boot-V1-ndk.so":
        "recovery/ramdisk/system/lib64/android.hardware.boot-V1-ndk.so",
    "system/lib64/android.hardware.health@1.0.so":
        "recovery/ramdisk/system/lib64/android.hardware.health@1.0.so",
    "lib/modules/xr_spi_mmio.ko": "vendor_dlkm/lib/modules/xr_spi_mmio.ko",
    "lib/modules/xiaomi_touch_violin.ko": "vendor_dlkm/lib/modules/xiaomi_touch_violin.ko",
    "lib/modules/nt36532_tc_touch_violin.ko":
        "vendor_dlkm/lib/modules/nt36532_tc_touch_violin.ko",
}

records = {}
for line in (tree / "recovery-files.txt").read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    src = dump / SOURCE_OVERRIDES.get(line, line)
    if not src.is_file():
        sys.exit(f"missing from ROM: {src}")
    dst = root / line
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)
    if "/bin/" in line:
        dst.chmod(0o755)
    records[str(dst.relative_to(tree))] = hashlib.sha1(dst.read_bytes()).hexdigest()

    # Touch firmware is shipped only under odm/firmware. The kernel's
    # firmware_class.path includes /odm/firmware, and the THP libraries open
    # their models by that absolute path, so a second copy under lib/firmware
    # is redundant (it used to be mirrored here; do not reintroduce it).

# Remove any legacy TA copies from the ramdisk. TAs are copied at boot from the
# active ROM and must not be bundled into the 100 MiB recovery image.
for partition in ("vendor", "odm"):
    ta_dir = root / partition / "mitee" / "ta"
    if ta_dir.is_dir():
        for ta in ta_dir.glob("*.ta"):
            ta.unlink()
        if not any(ta_dir.iterdir()):
            ta_dir.rmdir()
        parent = ta_dir.parent
        if parent.is_dir() and not any(parent.iterdir()):
            parent.rmdir()

# Recovery has no first-stage firmware mount of its own: point ueventd at the
# stock vendor firmware and the odm touch firmware. The stock vendor
# ueventd.rc has no uhid rules, but the host touch daemon injects input
# events through /dev/uhid and /dev/uinput.
ueventd = root / "vendor/etc/ueventd.rc"
text = ueventd.read_text()
prefix = ""
if "firmware_directories" not in text:
    prefix += "firmware_directories /vendor/firmware/ /odm/firmware/\n"
if "/dev/uhid" not in text:
    prefix += (
        "/dev/uhid                 0660   uhid   uhid\n"
        "/dev/uinput               0660   uhid   uhid\n"
        "/dev/xiaomi-touch         0666   system system\n"
        "/dev/xiaomi-thp           0664   system system\n"
    )
if prefix:
    ueventd.write_text(prefix + text)
records[str(ueventd.relative_to(tree))] = hashlib.sha1(ueventd.read_bytes()).hexdigest()

(tree / "recovery-files.sha1").write_text(
    "\n".join(f"{digest}  {path}" for path, digest in sorted(records.items())) + "\n"
)
total = sum((tree / path).stat().st_size for path in records)
print(f"{len(records)} files, {total // 1024} KiB")
