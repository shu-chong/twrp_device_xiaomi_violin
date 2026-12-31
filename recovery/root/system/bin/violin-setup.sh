#!/system/bin/sh
#
# Prepare the MiTEE secure stack for the ROM installed in the active slot.
#
# violin has no QSEECOM, no Weaver and no ssgtzd. Metadata decryption needs
# only these stock HALs:
#
#   tee-supplicant   loads the trusted applications from /vendor/mitee/ta
#                    and /odm/mitee/ta (about 61 MiB on OS4.0.6.0, deliberately
#                    NOT shipped in the 100 MiB recovery image)
#   keymint-mitee    KeyMint 3, for the wrappedkey_v0 metadata key
#   gatekeeper       AIDL Gatekeeper, for the synthetic password
#   boot-xring       AIDL boot control, for slot handling / fastbootd
#
# The HAL binaries and their 29 vendor libraries ship in the ramdisk and run
# from /twrplib (see violin-stage.sh). This script stages the TA images off
# the installed logical partitions, aligns the OS/patch levels with the ROM
# before KeyMint starts, then starts the services in dependency order.

LOG_TAG=violin-setup
SLOT=$(getprop ro.boot.slot_suffix)
MNT=/tmp/violin
LIB=/twrplib

log_msg() {
    echo "I:${LOG_TAG}: $1" >> /tmp/recovery.log
    echo "${LOG_TAG}: $1" > /dev/kmsg
}

# First match only: build.prop may repeat a key and init keeps the first.
read_prop() {
    grep -m1 "^$2=" "$1" 2>/dev/null | cut -d= -f2-
}

mount_ro() {
    dev=/dev/block/mapper/$1${SLOT}
    mkdir -p "${MNT}/$1"
    i=0
    while [ ! -e "${dev}" ] && [ "${i}" -lt 10 ]; do
        sleep 1
        i=$((i + 1))
    done
    # Stock firmware ships erofs; some custom ROMs use ext4.
    mount -t erofs -o ro "${dev}" "${MNT}/$1" 2>/dev/null ||
        mount -t ext4 -o ro "${dev}" "${MNT}/$1" 2>/dev/null ||
        log_msg "cannot mount ${dev}"
}

set_prop() {
    if [ -z "$2" ]; then
        log_msg "$1 not found in the installed ROM, keeping $(getprop "$1")"
        return
    fi
    resetprop "$1" "$2"
    log_msg "$1=$2"
}

# Start a service and wait for init to report it running. A start can be
# refused while TWRP briefly mounts over /vendor, so retry it. If the service
# has already entered init's crash-restart state, stop retrying immediately:
# MiTEE load failures are reported within one second. Repeated ctl.start
# requests otherwise defeat init's restart backoff and flood the logs.
start_service() {
    i=0
    while [ "${i}" -lt 5 ]; do
        state="$(getprop "init.svc.$1")"
        [ "${state}" = running ] && return 0
        if [ "${state}" = restarting ]; then
            setprop ctl.stop "$1"
            log_msg "$1 is restarting; aborting retries"
            return 1
        fi
        setprop ctl.start "$1"
        sleep 1
        i=$((i + 1))
    done
    setprop ctl.stop "$1"
    log_msg "$1 did not start"
    return 1
}

mount_ro vendor
mount_ro odm
mount_ro system

# Stage the trusted applications. /vendor/mitee/ta and /odm/mitee/ta are the
# absolute paths tee-supplicant hardcodes; mount a tmpfs over each so copying
# works whether or not TWRP still has the (read-only erofs) installed
# partitions mounted there.
for p in vendor odm; do
    src="${MNT}/${p}/mitee/ta"
    dst="/${p}/mitee/ta"
    mkdir -p "${dst}" || exit 1
    # Files can be 0644 and still be unreadable to system if the parent was
    # created under init's umask 077. Normalize both path components before
    # starting tee-supplicant, including when staging recreates the path.
    chmod 0755 "/${p}/mitee" "${dst}" || exit 1
    grep -q " ${dst} " /proc/mounts ||
        mount -t tmpfs -o mode=0755 tmpfs "${dst}" || log_msg "cannot stage ${dst}"
    # init mounts / shared (see violin-stage.sh). A shared TA overlay cannot
    # be unmounted by TWRP while it flashes an A/B ZIP: umount() returns
    # ENOTSUP and the console logs
    # "E:Failed to unmount '/vendor/mitee/ta'". Make it private immediately
    # after mounting, exactly like /twrplib.
    mount -o rprivate none "${dst}" || log_msg "cannot make ${dst} private"
    if [ -d "${src}" ]; then
        cp -a "${src}/." "${dst}/" && log_msg "staged ${p} trusted applications"
    else
        log_msg "no ${src}: KeyMint will not be able to load its TA"
    fi
done

# KeyMint binds key blobs to the OS version and patch levels it is started
# with, and refuses or upgrades blobs when they differ from the installed
# ROM. Read the real values from the installed system and vendor before
# KeyMint starts. Build-time values are conservative fallbacks if a property
# cannot be read; do not set them later than the supported ROM.
set_prop ro.build.version.release \
    "$(read_prop "${MNT}/system/system/build.prop" ro.build.version.release)"
set_prop ro.build.version.security_patch \
    "$(read_prop "${MNT}/system/system/build.prop" ro.build.version.security_patch)"
set_prop ro.vendor.build.security_patch \
    "$(read_prop "${MNT}/vendor/build.prop" ro.vendor.build.security_patch)"

umount "${MNT}/system" 2>/dev/null
umount "${MNT}/odm" 2>/dev/null
umount "${MNT}/vendor" 2>/dev/null

# tee-supplicant needs persist and the stock /data/vendor/mitee directory for
# its secure filesystem. /data is still a ramdisk until metadata decryption
# succeeds, so create the directory before the first TEE client starts.
mkdir -p /data/vendor/mitee
chmod 0775 /data/vendor/mitee
chown system system /data/vendor/mitee
grep -q " /mnt/vendor/persist " /proc/mounts ||
    mount -t ext4 -o noatime,nosuid,nodev /dev/block/by-name/persist /mnt/vendor/persist
mkdir -p /mnt/vendor/persist/data /mnt/vendor/persist/fdsd
setprop vendor.teefs_state ""

# tee-supplicant must be up before KeyMint opens its TEEC session.
tee_ok=0
if start_service vendor.tee-supplicant; then
    # Stock init sets this after tee-supplicant has started. The daemon's
    # property watcher uses the transition to finish its post-fs-data setup.
    setprop vold.post_fs_data_done 1
    tee_ok=1
    i=0
    while [ "$(getprop vendor.teefs_state)" != "ready" ] && [ "${i}" -lt 15 ]; do
        sleep 1
        i=$((i + 1))
    done
    [ "$(getprop vendor.teefs_state)" = "ready" ] ||
        log_msg "tee-supplicant did not report a ready TEE filesystem"
else
    log_msg "tee-supplicant unavailable; skipping secure HALs"
fi

# KeyMint first: metadata decryption needs only KeyMint, and TWRP gives it a
# limited wait. Gatekeeper follows for the lock-screen credential.
if [ "${tee_ok}" -eq 1 ]; then
    if start_service vendor.keymint-mitee; then
        start_service vendor.gatekeeper_default
    else
        log_msg "KeyMint unavailable; skipping Gatekeeper"
    fi
fi
start_service vendor.boot-xring
# touch_report is owned by the "on boot" action in init.recovery.O1_asic.rc.
# Do not start it again here: the early-started daemon must remain attached to
# the private /twrplib bind while TWRP mounts and releases /odm.
if [ "$(getprop init.svc.vendor.touch_report)" != "running" ]; then
    log_msg "vendor.touch_report is not running after TWRP storage setup"
fi
# The NVT IC leaves coordinate reporting off until the THP HAL enables it.
# Recovery has no framework HAL, and the firmware refresh during probe can
# reset it, so re-assert the switch once the host stack is running.
echo 1 > /proc/xm_htc_report_coordinate 2>/dev/null
setprop violin.setup.done 1

