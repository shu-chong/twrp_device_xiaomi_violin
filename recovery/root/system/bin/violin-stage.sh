#!/system/bin/sh
#
# Give the recovery's own secure stack a view of the ramdisk /vendor and /odm
# that the recovery can never mount over.
#
# The recovery mounts the installed vendor and odm over /vendor and /odm to
# read their properties and load modules, and kills whatever uses them before
# it unmounts. Services run from there were killed, restarted by init from the
# installed partitions, and kept them busy, so the recovery failed out with
# "problem with fstab". Run them from /twrplib instead: a private tmpfs whose
# binds keep pointing at the ramdisk whatever is mounted over /vendor and /odm.

LIB=/twrplib

mkdir -p "${LIB}"
mount -t tmpfs -o mode=0755 tmpfs "${LIB}" || exit 1
# init mounts / shared; keep this tmpfs private before adding the bind mounts.
mount -o private none "${LIB}" || exit 1

# TWRP's /odm/bin and /odm/etc point into a /vendor/odm that does not exist.
for d in bin etc; do
    [ -L "/odm/${d}" ] && rm "/odm/${d}" && mkdir "/odm/${d}"
done

for p in vendor odm; do
    mkdir -p "${LIB}/${p}"
    mount -o bind "/${p}" "${LIB}/${p}" || exit 1
    mount -o private none "${LIB}/${p}"
    # tee-supplicant hardcodes /vendor/mitee/ta and /odm/mitee/ta. Prepare
    # writable tmpfs mount points; violin-setup.sh fills them from the
    # installed ROM after the recovery releases those partitions.
    mkdir -p "/${p}/mitee/ta" || exit 1
    # init launches services with umask 077, so mkdir -p otherwise leaves
    # mitee root:root 0700. tee-supplicant runs as system and must traverse
    # this parent even when the ta directory is a separate 0755 tmpfs.
    chmod 0755 "/${p}/mitee" "/${p}/mitee/ta" || exit 1
done

# Prebuilt files in the recovery ramdisk can lose their executable bit.
chmod 0755 "${LIB}"/vendor/bin/* "${LIB}"/vendor/bin/hw/* "${LIB}"/odm/bin/* 2>/dev/null
exit 0

