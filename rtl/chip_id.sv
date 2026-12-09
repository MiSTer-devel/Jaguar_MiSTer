// The FPGA's unique 64-bit chip ID through altchip_id (100 MHz at most). The ID block is read
// again every 2^20 clocks from a free-running counter, so there is no power-up state for synthesis
// to fold away; id keeps the last complete read.
module chip_id
(
	input  wire        clk_50,
	output reg  [63:0] id
);
	reg  [19:0] cnt;
	reg         rst;
	reg         was_valid;
	wire [63:0] chip_id;
	wire        data_valid;

	always @(posedge clk_50) begin
		cnt       <= cnt + 20'd1;
		rst       <= (cnt[19:4] == 16'd0);
		was_valid <= data_valid;
		if (data_valid & was_valid)
			id <= chip_id;
	end

	altchip_id #(.DEVICE_FAMILY("Cyclone V")) altchip_id_inst
	(
		.clkin      (clk_50),
		.reset      (rst),
		.chip_id    (chip_id),
		.data_valid (data_valid)
	);
endmodule
