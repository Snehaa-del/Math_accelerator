`timescale 1 ns / 1 ps

	module sqrt_slave_lite_v1_0_S00_AXI #
	(
		// Users to add parameters here
		parameter N                  = 32,

		// User parameters ends
		// Do not modify the parameters beyond this line

		// Width of S_AXI data bus
		parameter integer C_S_AXI_DATA_WIDTH	= 32,
		// Width of S_AXI address bus
		parameter integer C_S_AXI_ADDR_WIDTH	= 4
	)
	(
		input  wire                              S_AXI_ACLK,
        input  wire                              S_AXI_ARESETN,
        input  wire [C_S_AXI_ADDR_WIDTH-1:0]    S_AXI_AWADDR,
        input wire [2:0] S_AXI_AWPROT,
        input  wire                              S_AXI_AWVALID,
        output reg                               S_AXI_AWREADY,
        input  wire [C_S_AXI_DATA_WIDTH-1:0]    S_AXI_WDATA,
        input  wire [C_S_AXI_DATA_WIDTH/8-1:0]  S_AXI_WSTRB,
        input  wire                              S_AXI_WVALID,
        output reg                               S_AXI_WREADY,
        output wire [1:0]                        S_AXI_BRESP,
        output reg                               S_AXI_BVALID,
        input  wire                              S_AXI_BREADY,
        input  wire [C_S_AXI_ADDR_WIDTH-1:0]    S_AXI_ARADDR,
        input wire [2:0] S_AXI_ARPROT,
        input  wire                              S_AXI_ARVALID,
        output reg                               S_AXI_ARREADY,
        output reg  [C_S_AXI_DATA_WIDTH-1:0]    S_AXI_RDATA,
        output wire [1:0]                        S_AXI_RRESP,
        output reg                               S_AXI_RVALID,
        input  wire                              S_AXI_RREADY
	);

	reg [C_S_AXI_DATA_WIDTH-1:0] slv_reg0;
    assign S_AXI_BRESP = 2'b00;
    assign S_AXI_RRESP = 2'b00;

    // -- Write Address Ready --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN)
            S_AXI_AWREADY <= 0;
        else if (!S_AXI_AWREADY && S_AXI_AWVALID && S_AXI_WVALID && !S_AXI_BVALID)
            S_AXI_AWREADY <= 1;
        else
            S_AXI_AWREADY <= 0;
    end

    // -- Write Data Ready --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN)
            S_AXI_WREADY <= 0;
        else if (!S_AXI_WREADY && S_AXI_WVALID && S_AXI_AWVALID && !S_AXI_BVALID)
            S_AXI_WREADY <= 1;
        else
            S_AXI_WREADY <= 0;
    end

    // -- Write Latch + 2-stage Start Pulse --
    // Stage 1 fires when handshake completes
    // Stage 2 delayed by 1 cycle so slv_reg0 is fully stable before core sees start
    reg start_pulse_r;
    reg start_pulse;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            slv_reg0      <= 0;
            start_pulse_r <= 0;
            start_pulse   <= 0;
        end else begin
            start_pulse_r <= 0;
            start_pulse   <= start_pulse_r; // 1-cycle delay

            if (S_AXI_AWREADY && S_AXI_AWVALID &&
                S_AXI_WREADY  && S_AXI_WVALID) begin
                if (S_AXI_AWADDR[3:2] == 2'b00) begin
                    slv_reg0      <= S_AXI_WDATA;
                    start_pulse_r <= 1;  // fires next cycle
                end
            end
        end
    end

    // -- Write Response --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN)
            S_AXI_BVALID <= 0;
        else if (S_AXI_AWREADY && S_AXI_AWVALID &&
                 S_AXI_WREADY  && S_AXI_WVALID  && !S_AXI_BVALID)
            S_AXI_BVALID <= 1;
        else if (S_AXI_BREADY && S_AXI_BVALID)
            S_AXI_BVALID <= 0;
    end

    // -- Read Address Ready --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN)
            S_AXI_ARREADY <= 0;
        else if (!S_AXI_ARREADY && S_AXI_ARVALID)
            S_AXI_ARREADY <= 1;
        else
            S_AXI_ARREADY <= 0;
    end

    // -- Square Root Core --
    wire [N/2-1:0] sq_root_out;
    wire           done_out;
    reg            result_done;
    reg [N/2-1:0]  result_latch;

    squareroot_core #(.N(N)) u_sqrt (
        .Clock   (S_AXI_ACLK),
        .reset   (~S_AXI_ARESETN),
        .start   (start_pulse),
        .num_in  (slv_reg0),
        .done    (done_out),
        .sq_root (sq_root_out)
    );

    // -- Latch Result When Done --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            result_done  <= 0;
            result_latch <= 0;
        end else begin
            if (done_out) begin
                result_done  <= 1;
                result_latch <= sq_root_out;
            end else if (start_pulse) begin
                result_done  <= 0;
            end
        end
    end

    // -- Read Data --
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RVALID <= 0;
            S_AXI_RDATA  <= 0;
        end else begin
            if (S_AXI_ARREADY && S_AXI_ARVALID && !S_AXI_RVALID) begin
                S_AXI_RVALID <= 1;
                case (S_AXI_ARADDR[3:2])
                    2'b00:   S_AXI_RDATA <= slv_reg0;
                    2'b01:   S_AXI_RDATA <= {result_done, 15'b0, result_latch};
                    default: S_AXI_RDATA <= 32'hDEADBEEF;
                endcase
            end else if (S_AXI_RVALID && S_AXI_RREADY)
                S_AXI_RVALID <= 0;
        end
    end

endmodule
