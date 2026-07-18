# Math Accelerator (Basys 3 + MicroBlaze)

A MicroBlaze soft-core system on the Basys 3 board with two custom AXI4-Lite
IP cores:

- **sqrt** — fixed-point square root accelerator (32-bit input, 16-bit output)
- **trigip** — CORDIC-based sin/cos accelerator (Q8.8 angle in, Q1.15 sin/cos out)

The application presents a UART menu over PuTTY letting the user choose
square root or sin/cos, enter a value, and read back the hardware result.

## Repository layout

```
application/src/   hello.c, platform.c, platform.h  - the Vitis application
ip/sqrt/           squareroot_core.v, AXI wrapper, top-level IP
ip/trigip/         trig_core.v (CORDIC), AXI wrapper, top-level IP
docs/              XDC constraints, system_wrapper.v, this README
```

## Hardware

- Board: Digilent Basys 3 (Artix-7)
- Toolchain: Vivado / Vitis 2025.2
- Processor: MicroBlaze, standalone BSP
- Interconnect: AXI SmartConnect
- UART: AXI Uartlite, 9600 baud, TXD=A18, RXD=B18 (see `docs/basys3.xdc`)

## Address map

| IP | Base address | Range |
|---|---|---|
| sqrt_0 | 0x4400_0000 | 4K |
| trigip_0 | 0x4401_0000 | 4K |
| axi_uartlite_0 | 0x4060_0000 | 64K |

(Actual addresses come from your project's generated `xparameters.h` —
confirm there before assuming these match your build.)

## sqrt register map (`sqrt_slave_lite_v1_0_S00_AXI`)

| Offset | Access | Meaning |
|---|---|---|
| `+0x0` | W | Input value (`slv_reg0`). Write also triggers a 1-cycle-delayed `start_pulse`. |
| `+0x4` | R | `{result_done, 15'b0, result_latch[15:0]}` — bit 31 = done, bits [15:0] = sqrt result |

C usage:
```c
Xil_Out32(SQRT_BASE_ADDR + 0x0, input_value);
u32 status;
do { status = Xil_In32(SQRT_BASE_ADDR + 0x4); } while ((status & 0x80000000) == 0);
u32 result = status & 0xFFFF;
```

## trigip register map (`trigip_slave_lite_v1_0_S00_AXI`)

| Offset | Access | Meaning |
|---|---|---|
| `+0x0`  | W | Angle input, Q8.8 fixed point, degrees, in low 16 bits (`slv_reg0`) |
| `+0x4`  | W | Control register (`slv_reg1`); bit 0 = 1 starts conversion (only takes effect if core is not busy) |
| `+0x8`  | R | Status (`slv_reg2`); bit 0 = done, bit 1 = busy |
| `+0xC`  | R | `cos_result`, Q1.15, sign-extended to 32 bits (`slv_reg3`) |
| `+0x10` | R | `sin_result`, Q1.15, sign-extended to 32 bits (`slv_reg4`) |

C usage:
```c
Xil_Out32(TRIGIP_BASE_ADDR + 0x0, (u32)(uint16_t)angle_q8_8);
Xil_Out32(TRIGIP_BASE_ADDR + 0x4, 0x1);
u32 status;
do { status = Xil_In32(TRIGIP_BASE_ADDR + 0x8); } while ((status & 0x1) == 0);
int32_t cos_val = (int32_t)Xil_In32(TRIGIP_BASE_ADDR + 0xC);
int32_t sin_val = (int32_t)Xil_In32(TRIGIP_BASE_ADDR + 0x10);
```

Fixed-point formats:
- Angle input: Q8.8 (degrees × 256), signed 16-bit, range roughly -90 to +90
- cos/sin output: Q1.15 (value × 32768), signed, range -1.0 to ~+1.0

## Known issues

See [`docs/known-issues.md`](docs/known-issues.md).

## Build steps (after cloning)

1. Import `ip/sqrt` and `ip/trigip` as custom IP repositories in Vivado.
2. Rebuild the block design, connecting both IPs via AXI SmartConnect to MicroBlaze.
3. Apply `docs/basys3.xdc` as your constraints file.
4. Generate Bitstream → Export Hardware (include bitstream, XSA) → overwrite existing XSA.
5. In Vitis: create/refresh platform from the XSA, then create an application component targeting standalone BSP on `microblaze_0`.
6. Copy `application/src/*` into your application's `src/` folder.
7. Build, program the device, open PuTTY at 9600 baud on the assigned COM port.
