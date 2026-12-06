# PDK display resources

Each subdirectory holds byte-for-byte copies from the staged public PDKs.
Paths below are relative to `/home/eda/pdks`.

| PDK | Local files | Source |
|---|---|---|
| GT2N | `display.drf`, `gt2_layer_colors.tcl` | `gt2n/techlib/gt2_layer_colors.{drf,tcl}` |
| ASAP7 | `display.drf` | `asap7/asap7_pdk_r1p7/cdslib/setup/display.drf` |
| FreePDK45 | `display.drf`, `SantanaDisplay.drf` | `freepdk45/FreePDK45/ncsu_basekit/cdssetup/display.drf` and `techfile/cni/SantanaDisplay.drf` under the same base kit |
| SKY130A | `sky130A.lyp` | `ciel/sky130A/libs.tech/klayout/tech/sky130A.lyp` |
| GF180MCU-D | `gf180mcu.lyp` | `ciel/gf180mcuD/libs.tech/klayout/tech/gf180mcu.lyp` |
| IHP SG13G2 | `sg13g2.lyp` | `ciel/ihp-sg13g2/libs.tech/klayout/tech/sg13g2.lyp` |

The `.lyp` files are KLayout layer properties. No standalone DRF or LYP
was found in the staged ICsprout55 source.

Use these copies to select and test palettes individually. The current
`ccstart` launcher loads GT2N's upstream Tcl palette.
