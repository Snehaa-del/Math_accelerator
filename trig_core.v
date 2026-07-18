`timescale 1 ns / 1 ps
module trig_core (
    input  wire               clk,
    input  wire               rst,
    input  wire                start,
    input  wire signed [15:0] angle_in,   // Q8.8 degrees, range -90 to +90
    output reg                done,
    output reg                busy,
    output reg  signed [15:0] cos_out,    // Q1.15
    output reg  signed [15:0] sin_out     // Q1.15
);
    localparam ITER = 10;
    reg signed [15:0] atan_table [0:ITER-1];
    initial begin
        atan_table[0] = 11520;
        atan_table[1] = 6801;
        atan_table[2] = 3593;
        atan_table[3] = 1824;
        atan_table[4] = 915;
        atan_table[5] = 458;
        atan_table[6] = 229;
        atan_table[7] = 115;
        atan_table[8] = 57;
        atan_table[9] = 29;
    end
    reg signed [15:0] x_reg, y_reg, z_reg;
    reg [3:0] count;
    reg start_d;
    wire signed [15:0] x_shifted = x_reg >>> count;
    wire signed [15:0] y_shifted = y_reg >>> count;
    wire d_sign = z_reg[15];
    always @(posedge clk) begin
        if (rst) begin
            busy <= 0; done <= 0; count <= 0; start_d <= 0;
            x_reg <= 0; y_reg <= 0; z_reg <= 0;
            cos_out <= 0; sin_out <= 0;
        end else begin
            start_d <= start;
            if (start && !start_d && !busy) begin
                x_reg <= 16'sd19898;
                y_reg <= 16'sd0;
                z_reg <= angle_in;
                count <= 0;
                busy <= 1;
                done <= 0;
            end else if (busy) begin
                if (count == ITER-1) begin
                    busy <= 0;
                    done <= 1;
                    if (!d_sign) begin
                        cos_out <= x_reg - y_shifted;
                        sin_out <= y_reg + x_shifted;
                    end else begin
                        cos_out <= x_reg + y_shifted;
                        sin_out <= y_reg - x_shifted;
                    end
                end else begin
                    if (!d_sign) begin
                        x_reg <= x_reg - y_shifted;
                        y_reg <= y_reg + x_shifted;
                        z_reg <= z_reg - atan_table[count];
                    end else begin
                        x_reg <= x_reg + y_shifted;
                        y_reg <= y_reg - x_shifted;
                        z_reg <= z_reg + atan_table[count];
                    end
                    count <= count + 1;
                end
            end else begin
                done <= 0;
            end
        end
    end
endmodule
