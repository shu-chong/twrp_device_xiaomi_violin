# TWRP device tree for Xiaomi Pad 7S Pro 12.5 (violin)

## Supported devices

| Codename | Device |
| -------- | ------ |
| violin   | Xiaomi Pad 7S Pro 12.5 (25053RP5CC) |

## Features

- [x] ADB
- [x] Data decryption
- [x] Display
- [x] Fastbootd
- [x] Flashing
- [x] MTP
- [x] Sideload
- [x] Touch


## Rotation and layout

- ROM baseline: HyperOS 4 `OS4.0.6.0.XOTCNXM`.
- Panel: native `3200x2136`; recovery uses the preferred `120 Hz` mode.
- Default recovery rotation: `270°`. `init.recovery.O1_asic.rc` sets
  `ro.minui.default_rotation=ROTATION_LEFT`, which overrides `TW_ROTATION`.

To use the unrotated panel orientation:

1. Set `TW_ROTATION := 0` in `BoardConfig.mk` (commenting it out also uses the
   default `0`).
2. Change `ro.minui.default_rotation` in `init.recovery.O1_asic.rc` from
   `ROTATION_LEFT` to `ROTATION_NONE`, or remove that override. It takes
   precedence over `TW_ROTATION`.
3. Recheck `ro.twrp.touch.rotation`, `RECOVERY_TOUCHSCREEN_SWAP_XY` and
   `RECOVERY_TOUCHSCREEN_FLIP_Y` together and verify touch on-device. Clear any
   saved `persist.twrp.rotation` override.



## Build it yourself
- [TWRP-Test/platform_manifest_twrp_aosp](https://github.com/TWRP-Test/platform_manifest_twrp_aosp)

```sh
source build/envsetup.sh
lunch twrp_violin-bp2a-eng
mka recoveryimage
```

The output is `out/target/product/violin/recovery.img`.

