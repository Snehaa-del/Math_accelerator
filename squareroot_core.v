module squareroot_core
    #(parameter N = 32)
    (
        input  wire            Clock,
        input  wire            reset,
        input  wire            start,
        input  wire [N-1:0]    num_in,
        output reg             done,
        output reg  [N/2-1:0]  sq_root
    );
    reg [N-1:0]   a;
    reg [N/2-1:0] q;
    reg [N/2+1:0] r; // Remainder register
    reg [5:0]     i;

    // Combinational logic for the trial subtraction
    wire [N/2+1:0] trial_sub = {r[N/2-1:0], a[N-1:N-2]} - {q, 2'b01};
    always @(posedge Clock or posedge reset) begin
        if (reset) begin
            done    <= 1'b0;
            sq_root <= 0;
            i       <= 0;
            a       <= 0;
            q       <= 0;
            r       <= 0;
        end
        else begin
            done <= 1'b0;
            if (start && i == 0) begin
                a     <= num_in;
                i     <= 1;
                q     <= 0;
                r     <= 0;
            end
            else if (i > 0) begin
                i <= i + 1;

                // Shift 2 bits from input 'a' into remainder 'r'
                // Evaluate the subtraction result
                if (trial_sub[N/2+1] == 1'b0) begin // Result is positive or zero
                    r <= trial_sub;
                    q <= {q[N/2-2:0], 1'b1};
                end else begin // Result is negative
                    r <= {r[N/2-1:0], a[N-1:N-2]};
                    q <= {q[N/2-2:0], 1'b0};
                end

                a <= {a[N-3:0], 2'b0};
                if (i == N/2) begin
                    done    <= 1'b1;
                    i       <= 0;
                    // Latch final calculated value directly
                    if (trial_sub[N/2+1] == 1'b0)
                        sq_root <= {q[N/2-2:0], 1'b1};
                    else
                        sq_root <= {q[N/2-2:0], 1'b0};
                end
            end
        end
    end
endmodule
