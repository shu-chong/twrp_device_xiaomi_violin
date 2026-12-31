#!/system/bin/sh
#
# TWRP invokes this supported recovery-startup hook before showing the
# startup decrypt prompt. Keep that prompt behind the NVT/THP touch startup.
# The hook runs on TWRP's startup worker; the GUI/LVGL animation stays active.

log_startup() {
    echo "I:violin-touch-startup: $1" >> /tmp/recovery.log
}

touch_stack_ready() {
    [ "$(getprop init.svc.vendor.touch_report)" = "running" ] || return 1

    touchscreen=0
    for name_file in /sys/class/input/event*/device/name; do
        [ -r "${name_file}" ] || continue
        if [ "$(cat "${name_file}" 2>/dev/null)" = "NVTCapacitiveTouchScreen" ]; then
            touchscreen=1
            break
        fi
    done
    [ "${touchscreen}" -eq 1 ] || return 1

    [ -r /proc/tp_fw_version ] || return 1
    grep -q 'fw_ver:0x' /proc/tp_fw_version 2>/dev/null
}

attempt=0
while [ "${attempt}" -lt 5 ]; do
    if touch_stack_ready; then
        log_startup "touch driver and firmware are ready; settling for 2 seconds"
        sleep 2
        exit 0
    fi
    sleep 1
    attempt=$((attempt + 1))
done

# Fail open after a bounded wait so a missing diagnostic node cannot keep
# recovery on its splash indefinitely.
log_startup "touch readiness was not confirmed after 5 seconds; continuing startup"
exit 0
