#!/system/bin/sh

LOG_TAG=violin-performance

log_msg() {
    echo "I:${LOG_TAG}: $1" >> /tmp/recovery.log
}

write_node() {
    path="$1"
    value="$2"
    [ -e "${path}" ] || return 0
    printf '%s\n' "${value}" > "${path}" 2>/dev/null ||
        log_msg "cannot write ${path}=${value}"
}

log_msg "applying XRing recovery scheduler setup"

write_node /sys/kernel/qos_inherit/inherit_enable 0x3ff
write_node /sys/kernel/qos_sched/sched_enable 1
write_node /sys/kernel/speedlock/sl_enable 1

write_node /proc/sys/walt/sched_early_downmigrate "1995 1669 1204"
write_node /proc/sys/walt/sched_early_upmigrate "1669 1575 1077"
write_node /proc/sys/walt/sched_sbt_pause_cpus 0x200
write_node /proc/sys/walt/sched_sbt_delay_windows 10
write_node /proc/sys/walt/sched_boost 0
write_node /proc/sys/walt/sched_global_boost_min_uclamp 0
write_node /proc/sys/walt/sched_spread_affinity_restrict_cpumask 0x300
write_node /proc/sys/walt/sched_spread_affinity_assist_cpumask 0xf0

write_node /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive 1
write_node /dev/cpuctl/foreground/cpu.uclamp.latency_sensitive 0
write_node /proc/sys/kernel/sched_util_clamp_min_rt_default 0

write_node /sys/devices/system/cpu/cpu8/core_ctl/max_cpus 2
write_node /sys/devices/system/cpu/cpu8/core_ctl/min_cpus 0
write_node /sys/devices/system/cpu/cpu8/core_ctl/min_partial_cpus 0
write_node /sys/devices/system/cpu/cpu8/core_ctl/task_thres 2
write_node /sys/devices/system/cpu/cpu8/core_ctl/nrrun_cpu_mask 0x300
write_node /sys/devices/system/cpu/cpu8/core_ctl/nrrun_cpu_misfit_mask 0x0f0
write_node /sys/devices/system/cpu/cpu8/core_ctl/assist_cpu_mask 0x0f0
write_node /sys/devices/system/cpu/cpu8/core_ctl/assist_cpu_misfit_mask 0x00f
write_node /sys/devices/system/cpu/cpu8/core_ctl/busy_up_thres "60 60"
write_node /sys/devices/system/cpu/cpu8/core_ctl/busy_down_thres "30 30"
write_node /sys/devices/system/cpu/cpu8/core_ctl/not_preferred "0 1"
write_node /sys/devices/system/cpu/cpu8/core_ctl/offline_delay_ms 100
write_node /sys/devices/system/cpu/cpu8/core_ctl/enable 1

for cpu in 0 1 2 3 4 5 6 7; do
    mode="0 5 5"
    [ "${cpu}" -lt 2 ] && mode="4 5 5"
    [ "${cpu}" -ge 4 ] && mode="0 7 7"
    write_node "/sys/devices/system/cpu/xring_idle/cpu${cpu}/ret_mode" "${mode}"
done

write_node /sys/class/devfreq/l3_devfreq/governor powersave

for node in \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:l3c/dvfs_gov:memlat:l3c:c0/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:l3c/dvfs_gov:memlat:l3c:c1/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:l3c/dvfs_gov:memlat:l3c:c2/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:l3c/dvfs_gov:memlat:l3c:c3/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:ddr/dvfs_gov:memlat:ddr:c0/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:ddr/dvfs_gov:memlat:ddr:c1/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:ddr/dvfs_gov:memlat:ddr:c2/enable \
    /sys/devices/platform/dvfs_gov/dvfs_gov:memlat/dvfs_gov:memlat:ddr/dvfs_gov:memlat:ddr:c3/enable; do
    write_node "${node}" 1
done

log_msg "XRing recovery scheduler setup complete"
exit 0
