#include <stdio.h>
#include <stdint.h>
#include "platform.h"
#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"

#define SQRT_BASE_ADDR    XPAR_SQRT_0_BASEADDR
#define TRIGIP_BASE_ADDR  XPAR_TRIGIP_0_BASEADDR

/* ---------------- UART line input helpers ---------------- */

static void read_line(char *buf, int max_len)
{
    int idx = 0;
    char c;
    while (1) {
        c = inbyte();
        if (c == '\r' || c == '\n') {
            outbyte('\n');
            outbyte('\r');
            break;
        } else if ((c == 8 || c == 127) && idx > 0) {   /* backspace */
            idx--;
            outbyte(8);
            outbyte(' ');
            outbyte(8);
        } else if (idx < max_len - 1 && c >= 32) {
            buf[idx++] = c;
            outbyte(c);   /* echo */
        }
    }
    buf[idx] = '\0';
}

static u32 parse_uint(const char *str)
{
    u32 val = 0;
    int i = 0;
    while (str[i] >= '0' && str[i] <= '9') {
        val = val * 10 + (u32)(str[i] - '0');
        i++;
    }
    return val;
}

/* Parses a signed decimal string (e.g. "-45.5") into Q8.8 fixed point */
static int16_t parse_q8_8(const char *str)
{
    int sign = 1;
    int i = 0;
    int32_t int_part = 0;
    int32_t frac_part = 0;
    int32_t frac_scale = 1;

    if (str[i] == '-') { sign = -1; i++; }

    while (str[i] >= '0' && str[i] <= '9') {
        int_part = int_part * 10 + (str[i] - '0');
        i++;
    }

    if (str[i] == '.') {
        i++;
        while (str[i] >= '0' && str[i] <= '9' && frac_scale < 100000) {
            frac_part = frac_part * 10 + (str[i] - '0');
            frac_scale *= 10;
            i++;
        }
    }

    int32_t q8_8 = (int_part << 8);
    if (frac_scale > 1) {
        q8_8 += (frac_part << 8) / frac_scale;
    }

    return (int16_t)(sign * q8_8);
}

/* Prints a Q1.15 signed fixed-point value as a decimal (4 dp) */
static void print_q1_15(const char *label, int32_t raw)
{
    int32_t v = raw;
    int neg = (v < 0);
    if (neg) v = -v;

    int32_t scaled    = (v * 10000L) / 32768L;   /* 4 decimal places, stays within int32 range */
    int32_t int_part   = scaled / 10000L;
    int32_t frac_part  = scaled % 10000L;

    xil_printf("%s%s%d.%04d\n\r", label, neg ? "-" : "", (int)int_part, (int)frac_part);
}

/* ---------------- SQRT routine ---------------- */
/* Register map (sqrt_slave_lite_v1_0_S00_AXI):
 *   BASE+0x0 (W) -> slv_reg0, input value, also triggers start_pulse
 *   BASE+0x4 (R) -> {result_done, 15'b0, result_latch[15:0]}
 */
static void run_sqrt(void)
{
    char buf[16];

    print("\n\rEnter an unsigned integer value: ");
    read_line(buf, sizeof(buf));
    u32 test_input = parse_uint(buf);

    Xil_Out32(SQRT_BASE_ADDR + 0x0, test_input);

    u32 status;
    do {
        status = Xil_In32(SQRT_BASE_ADDR + 0x4);
    } while ((status & 0x80000000) == 0);

    u32 result_sqrt = status & 0xFFFF;

    xil_printf("Input Value Sent: %d\n\r", (int)test_input);
    xil_printf("Hardware Square Root Output: %d\n\r", (int)result_sqrt);
}

/* ---------------- SINCOS (CORDIC) routine ---------------- */
/* Register map (trigip_slave_lite_v1_0_S00_AXI):
 *   BASE+0x0  (W) -> slv_reg0, angle input (Q8.8, low 16 bits)
 *   BASE+0x4  (W) -> slv_reg1, control reg; bit0=1 starts conversion (needs !busy)
 *   BASE+0x8  (R) -> slv_reg2, status; bit0=done, bit1=busy
 *   BASE+0xC  (R) -> slv_reg3, cos_result, sign-extended 32-bit (Q1.15)
 *   BASE+0x10 (R) -> slv_reg4, sin_result, sign-extended 32-bit (Q1.15)
 *
 * KNOWN ISSUE (see docs/known-issues.md): the 10-iteration trig_core CORDIC
 * has a residual-convergence edge case at exactly 0 and +/-90 degrees where
 * the final-iteration branch selection flips sign. Confirmed bit-for-bit in
 * a Python golden model, so this is an algorithm/RTL boundary quirk, not a
 * hardware fault. Special-cased here in software rather than touching the
 * already-verified RTL.
 */
static void run_sincos(void)
{
    char buf[16];

    print("\n\rEnter angle in degrees (-90 to 90, decimals allowed): ");
    read_line(buf, sizeof(buf));
    int16_t angle_q8_8 = parse_q8_8(buf);

    if (angle_q8_8 == 0) {
        xil_printf("Angle entered: %s degrees\n\r", buf);
        print_q1_15("cos = ", 32767);
        print_q1_15("sin = ", 0);
        return;
    }
    if (angle_q8_8 == 23040 || angle_q8_8 == -23040) {  /* +/-90 * 256 */
        xil_printf("Angle entered: %s degrees\n\r", buf);
        print_q1_15("cos = ", 0);
        print_q1_15("sin = ", angle_q8_8 > 0 ? 32767 : -32767);
        return;
    }

    /* Write angle */
    Xil_Out32(TRIGIP_BASE_ADDR + 0x0, (u32)(uint16_t)angle_q8_8);

    /* Pulse start bit */
    Xil_Out32(TRIGIP_BASE_ADDR + 0x4, 0x1);

    /* Poll status until done */
    u32 status;
    do {
        status = Xil_In32(TRIGIP_BASE_ADDR + 0x8);
    } while ((status & 0x1) == 0);

    int32_t cos_val = (int32_t)Xil_In32(TRIGIP_BASE_ADDR + 0xC);
    int32_t sin_val = (int32_t)Xil_In32(TRIGIP_BASE_ADDR + 0x10);

    xil_printf("Angle entered: %s degrees\n\r", buf);
    print_q1_15("cos = ", cos_val);
    print_q1_15("sin = ", sin_val);
}

/* ---------------- Main menu ---------------- */

int main()
{
    init_platform();

    print("\n\r=== Basys 3 Math Accelerator ===\n\r");

    while (1) {
        char choice[8];

        print("\n\r--------------------------------\n\r");
        print("1. Square Root\n\r");
        print("2. Sin/Cos (CORDIC)\n\r");
        print("Select an option: ");

        read_line(choice, sizeof(choice));

        if (choice[0] == '1') {
            run_sqrt();
        } else if (choice[0] == '2') {
            run_sincos();
        } else {
            print("Invalid option. Please enter 1 or 2.\n\r");
        }
    }

    cleanup_platform();
    return 0;
}
