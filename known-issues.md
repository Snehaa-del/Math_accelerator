# Known issues

## trig_core: sign flip at exactly 0 degrees and +/-90 degrees

**Symptom:** at `angle_in = 0`, `cos_out` returns `-32768` (i.e. -1.0000)
instead of the expected `+32767` (~1.0000). At `angle_in = +90*256`
(23040), `sin_out` returns `-32768` instead of `+32767`. The companion
value (the one that should be ~0) is correct in both cases.

**Confirmed:** every other tested angle (1, -1, 45, 60, -45, 89, -89)
matches theoretical sin/cos within ~0.1-0.2%, which is normal error for a
10-iteration CORDIC. The bug is confined to exactly these two boundary
inputs.

**Root cause:** bit-for-bit reproduced in a Python model of the exact
16-bit signed register arithmetic used in `trig_core.v` (same
`atan_table`, same last-iteration branch selection via
`d_sign = z_reg[15]`). Because the model reproduces the bug exactly, this
is a property of the algorithm/fixed-point convergence at these specific
inputs, not an FPGA/synthesis/timing issue. At `angle_in = 0` and
`angle_in = +-90*256`, the residual `z_reg` after 9 iterations lands on
the "wrong side" of zero, flipping the final-iteration branch and
inverting the sign of whichever output term (`x` or `y`) is large at that
angle.

**Fix applied:** `run_sincos()` in `application/src/hello.c`
special-cases `angle_q8_8 == 0` and `angle_q8_8 == +-23040` and returns
the known-correct values directly, skipping the hardware call for those
two inputs. The RTL itself is left untouched since it is otherwise
verified correct.

**If you want to fix this in RTL instead:** the likely fix is to force
the final-iteration branch decision based on `z_reg == 0` (treat exact
zero residual as positive) rather than purely on the sign bit, or to
special-case the initial `angle_in == 0` / `angle_in == +-90*256` cases
before entering the iteration loop.

## AXI4-Lite integration checklist (recurring across both IPs)

- `ext_reset_in` on MicroBlaze must be tied to a constant high (1), or
  the core gets stuck in reset.
- UART TX/RX must be assigned to A18/B18 on the Basys3 XDC.
- Baud rate must match between the AXI UartLite IP configuration and
  PuTTY (9600 in this project).
- `xil_printf` in the standalone BSP does not support `%f` — all
  fixed-point values must be printed via integer scaling (see
  `print_q1_15()` in `hello.c`).
- After any hardware change, the full rebuild chain must be run without
  skipping steps: Generate Bitstream -> Export Hardware (overwrite XSA)
  -> Vitis: regenerate/re-import platform -> Build App -> Program Device.
  Skipping XSA re-export causes the application to run against a stale
  address map or stale bitstream.

## Fixed-point printing overflow (application-side, already fixed)

An earlier version of `print_q1_15()` scaled values by `100000` before
dividing, e.g. `(v * 100000L) / 32768L`. Since `v` can be up to `32768`
and `long` is 32-bit on MicroBlaze, this multiplication overflows
`int32_t` range (max ~2.147e9) and produces garbled output (e.g.
`"0.-60271"` instead of `"-0.60271"`). Fixed by scaling by `10000`
instead (4 decimal places), which stays within range for all valid Q1.15
inputs.
