// GameDrive cart emulation in the $F16000 window.
//
// GD_Install downloads our BIOS blob through the SPI handshake at $F16002-$F16005.
// The blob then does its own FAT work through the registers and RAM below.
//
//   $F16010-$F16039  control registers (word access)
//   $F16040-$F163FF  ROM: the BIOS extension and the GPU read handler
//   $F16400-$F167FF  scratch RAM
//   $F16800-$F16BFF  two 512-byte sector buffers, filled and drained by hps_io
//   $F16C00-$F16FFF  RAM for the BIOS's own state
//
// Sector words arrive little-endian from the HPS, so bytes are swapped to keep
// sector byte 0 at the even (upper) address for the 68000.

module gamedrive #(
	parameter CLK_HZ = 106363636,
	parameter BAUD   = 115200
) (
	input  wire        clk,
	input  wire        rst_n,
	input  wire        enable,

	input  wire        cs,
	input  wire        rd,
	input  wire        wr,
	input  wire  [1:0] be,           // write lanes: [1] = D15-8 (even address), [0] = D7-0
	input  wire [23:0] addr,
	input  wire [15:0] wdata,
	output wire [15:0] rdata,
	output wire        oe,

	output reg  [31:0] sd_lba,
	output reg         sd_rd = 1'b0,
	output reg         sd_wr = 1'b0,
	input  wire        sd_ack,
	input  wire  [7:0] sd_buff_addr,
	input  wire [15:0] sd_buff_dout,
	output wire [15:0] sd_buff_din,
	input  wire        sd_buff_wr,
	input  wire        img_mounted,
	input  wire        img_readonly,
	input  wire [63:0] img_size,

	output wire        uart_txd,
	input  wire        uart_rxd,

	output reg         led,
	output wire        reset_req,

	output reg  [23:0] rom_pages = 24'h543210,  // cart bank per 1 MB window $800000-$DFFFFF, a nibble each
	output reg         rom_we = 1'b0,           // console writes reach the cart image
	output reg         rom_flat = 1'b0,         // paging or writes used since reset: no small-ROM mirrors
	output reg         irq = 1'b0,              // a sector finished, to Jerry's external interrupt

	input  wire [63:0] serial_seed,             // the FPGA's chip ID, for the cart serial
	input  wire        serial_valid
);

	`include "rtl/gdbios/gdbios_size.vh"

	localparam [23:0] ADDR_BASE  = 24'hF16000;
	localparam [23:0] ADDR_CMD   = 24'hF16002;
	localparam [23:0] ADDR_DATA  = 24'hF16004;
	localparam [23:0] ADDR_DATA8 = 24'hF16005;

	localparam [15:0] BLOB_BYTES = GDBIOS_BYTES[15:0];

	//wire reg_select = addr[23:8] == 16'hF160;

	wire addr_base = cs & (addr[11:0] == 12'h000);
	wire addr_cmd = cs & (addr[11:0] == 12'h002);
	wire addr_data = cs & (addr[11:0] == 12'h004);
	wire addr_data8 = cs & (addr[11:0] == 12'h005);

	// in_range = addr_cmd | addr_data | addr_data8;

	wire [11:0] reg_off = {addr[11:1], 1'b0};
	wire        win_sel = (addr[11:10] != 2'b00);
	wire        rom_sel = (addr[11:10] == 2'b00) & (addr[9:6] != 4'b0000);

	assign oe = cs & enable & rd;

	// Status bits consumed by RAPTOR_GD_Init:
	// CMD[15] busy: keep low for no-wait behavior
	// CMD[5]  pre-transfer wait: keep low
	// CMD[3]  sync bit: toggled by writes 0x10/0x11
	reg sync_bit3;
	wire [15:0] cmd_status = {1'b0, 9'b0, 1'b0, 1'b0, sync_bit3, 3'b000};

	// XFER16 emulation state used during the pre-download handshake.
	reg        xfer_active;
	reg        xfer_phase;     // 0 -> return high byte, 1 -> return low byte
	reg [15:0] xfer_word;
	reg [3:0]  xfer_idx;

	// Blob streaming mode (entered after length xfer completes).
	reg        download_mode;
	reg [15:0] download_ptr;

	wire [7:0] blob_q;

	spram_sz #(
		.addr_width    (12),
		.data_width    (8),
		.numwords      (GDBIOS_DEPTH),
		.mem_init_file ("rtl/gdbios/gdbios.mif"),
		.mem_name      ("GDBS")
	) blob_rom (
		.clock   (clk),
		.address (download_ptr[11:0]),
		.q       (blob_q)
	);

	function [15:0] xfer_response;
		input [3:0] idx;
		begin
			case (idx)
				4'd0: xfer_response = 16'h0000;                 // probe discard
				4'd1: xfer_response = 16'h0000;                 // probe param
				4'd2: xfer_response = 16'h0113;                 // firmware 1.13
				4'd3: xfer_response = 16'h0000;                 // version lo
				4'd4: xfer_response = 16'h0000;                 // setup discard
				4'd5: xfer_response = 16'h0000;                 // setup discard
				4'd6: xfer_response = BLOB_BYTES;               // download length
				default: xfer_response = 16'h0000;
			endcase
		end
	endfunction

	reg        old_cs;
	reg [11:1] old_addr;
	reg        old_wr;
	reg        old_strobe;
	reg  [1:0] wr_age;                  // clocks this access has had a byte lane, up to 2
	reg        wr_done;

	// The select rising starts a bus cycle (the install handshake goes by that). The GPU's
	// back-to-back cycles keep the select asserted, so an access also starts when the word address
	// or the direction changes, or a byte lane comes on. A write is taken once per access, on its
	// third clock with a byte lane, so byte writes land in the right half and the data has settled
	// (a bus state lasts at least one 4-clock chip cycle).
	wire cycle_start = enable & ~old_cs & cs;
	wire wr_strobe   = enable & cs & wr & (|be);
	wire acc_start   = cycle_start | (enable & cs & ((addr[11:1] != old_addr) | (wr != old_wr))) |
	                   (wr_strobe & ~old_strobe);
	wire wr_take     = wr_strobe & (wr_age == 2'd2) & ~wr_done & ~acc_start;

	wire reg_rd = acc_start & rd & ~win_sel;
	wire reg_wr = wr_take & ~win_sel;
	wire ram_wr = wr_take & win_sel;

	// ---------------------------------------------------------------------------------------------
	// Scratch RAM, sector buffers and BIOS RAM, one block RAM per byte lane.

	wire [10:0] ram_addr_a = {addr[11:10], addr[9:1]};
	reg         sd_buf;
	wire [10:0] ram_addr_b = {2'b10, sd_buf, sd_buff_addr};
	wire        ram_wr_b   = sd_ack & sd_buff_wr;
	wire  [7:0] ram_hi_a, ram_lo_a, ram_hi_b, ram_lo_b;

	dpram #(.addr_width(11), .data_width(8)) ram_hi (
		.clock     (clk),

		.address_a (ram_addr_a),
		.data_a    (wdata[15:8]),
		.wren_a    (ram_wr & be[1]),
		.q_a       (ram_hi_a),

		.address_b (ram_addr_b),
		.data_b    (sd_buff_dout[7:0]),
		.wren_b    (ram_wr_b),
		.q_b       (ram_hi_b)
	);

	dpram #(.addr_width(11), .data_width(8)) ram_lo (
		.clock     (clk),

		.address_a (ram_addr_a),
		.data_a    (wdata[7:0]),
		.wren_a    (ram_wr & be[0]),
		.q_a       (ram_lo_a),

		.address_b (ram_addr_b),
		.data_b    (sd_buff_dout[15:8]),
		.wren_b    (ram_wr_b),
		.q_b       (ram_lo_b)
	);

	assign sd_buff_din = {ram_lo_b, ram_hi_b};

	// ---------------------------------------------------------------------------------------------
	// Sector transfers. Kept out of the console reset so an hps_io request always completes.

	reg        mounted = 1'b0, readonly = 1'b0, changed = 1'b0;
	reg [31:0] size_sectors = 32'd0;
	reg        sd_busy = 1'b0, sd_error = 1'b0, sd_acked = 1'b0;
	reg [15:0] lba_hi = 16'd0;

	wire sd_cmd_wr = reg_wr & (reg_off == 12'h01C);
	reg  sd_done = 1'b0;    // one cycle as a transfer finishes

	always @(posedge clk) begin
		if (img_mounted) begin
			mounted      <= |img_size;
			readonly     <= img_readonly;
			size_sectors <= img_size[40:9];
			changed      <= 1'b1;
		end

		if (sd_cmd_wr & wdata[15])
			changed <= 1'b0;

		if (reg_wr & ~sd_busy & (reg_off == 12'h010)) lba_hi <= wdata;
		if (reg_wr & ~sd_busy & (reg_off == 12'h012)) sd_lba <= {lba_hi, wdata};

		sd_done <= 1'b0;
		if (sd_cmd_wr & ~sd_busy & (wdata[2:0] != 3'b000)) begin
			if (~mounted | (wdata[1] & readonly)) begin
				sd_error <= 1'b1;
			end else begin
				sd_error <= 1'b0;
				sd_buf   <= wdata[8];
				sd_rd    <= wdata[0] | wdata[2];
				sd_wr    <= wdata[1];
				if (wdata[2]) sd_lba <= sd_lba + 32'd1;
				sd_busy  <= 1'b1;
				sd_acked <= 1'b0;
			end
		end

		if (sd_ack) begin
			sd_rd    <= 1'b0;
			sd_wr    <= 1'b0;
			sd_acked <= 1'b1;
		end else if (sd_acked) begin
			sd_busy  <= 1'b0;
			sd_acked <= 1'b0;
			sd_done  <= 1'b1;
		end
	end

	wire [15:0] sd_stat = {11'd0, changed, readonly, mounted, sd_error, sd_busy};

	// ---------------------------------------------------------------------------------------------
	// Serial link, 8N1 at a fixed rate.

	localparam integer BIT_CLKS = (CLK_HZ + BAUD / 2) / BAUD;
	localparam integer BIT_LAST_I = BIT_CLKS - 1;
	localparam integer HALF_BIT_I = BIT_CLKS / 2;
	localparam [15:0] BIT_LAST = BIT_LAST_I[15:0];
	localparam [15:0] HALF_BIT = HALF_BIT_I[15:0];

	// 64 bytes keeps this out of the nearly full M10K budget.
	(* ramstyle = "MLAB, no_rw_check" *) reg [7:0] tx_fifo [0:63];
	reg  [6:0] tx_wp, tx_rp;
	wire [6:0] tx_count = tx_wp - tx_rp;
	wire       tx_full  = tx_count[6];
	reg  [9:0] tx_shift;
	reg [15:0] tx_cnt;
	reg  [3:0] tx_bits;
	reg        tx_busy = 1'b0;

	wire uart_data_wr = reg_wr & (reg_off == 12'h020);

	always @(posedge clk) begin
		if (uart_data_wr & ~tx_full) begin
			tx_fifo[tx_wp[5:0]] <= wdata[7:0];
			tx_wp <= tx_wp + 7'd1;
		end

		if (~tx_busy) begin
			if (tx_count != 0) begin
				tx_shift <= {1'b1, tx_fifo[tx_rp[5:0]], 1'b0};
				tx_rp    <= tx_rp + 7'd1;
				tx_cnt   <= BIT_LAST;
				tx_bits  <= 4'd0;
				tx_busy  <= 1'b1;
			end
		end else if (tx_cnt != 0) begin
			tx_cnt <= tx_cnt - 16'd1;
		end else begin
			tx_cnt   <= BIT_LAST;
			tx_shift <= {1'b1, tx_shift[9:1]};
			tx_bits  <= tx_bits + 4'd1;
			if (tx_bits == 4'd9) tx_busy <= 1'b0;
		end

		if (~rst_n) begin
			tx_wp   <= 7'd0;
			tx_rp   <= 7'd0;
			tx_busy <= 1'b0;
		end
	end

	assign uart_txd = tx_busy ? tx_shift[0] : 1'b1;

	reg  [2:0] rx_sync;
	reg  [1:0] rx_state = 2'd0;
	reg [15:0] rx_cnt;
	reg  [2:0] rx_bits;
	reg  [7:0] rx_shift;
	reg [10:0] rx_wp = 11'd0, rx_rp = 11'd0, rx_wp_d = 11'd0;
	reg        rx_push = 1'b0, rx_over = 1'b0;
	wire [10:0] rx_count = rx_wp - rx_rp;
	wire       rx_avail = rx_wp_d != rx_rp;            // a cycle late so the RAM read has settled
	wire [7:0] rx_q;

	wire uart_data_rd = reg_rd & (reg_off == 12'h020);
	wire uart_stat_rd = reg_rd & (reg_off == 12'h022);

	always @(posedge clk) begin
		rx_sync <= {rx_sync[1:0], uart_rxd};
		rx_push <= 1'b0;
		rx_wp_d <= rx_wp;

		case (rx_state)
			2'd0: if (~rx_sync[2]) begin
				rx_cnt   <= HALF_BIT;
				rx_state <= 2'd1;
			end

			2'd1: if (rx_cnt != 0) begin
				rx_cnt <= rx_cnt - 16'd1;
			end else if (rx_sync[2]) begin
				rx_state <= 2'd0;                           // glitch, not a start bit
			end else begin
				rx_cnt   <= BIT_LAST;
				rx_bits  <= 3'd0;
				rx_state <= 2'd2;
			end

			2'd2: if (rx_cnt != 0) begin
				rx_cnt <= rx_cnt - 16'd1;
			end else begin
				rx_cnt   <= BIT_LAST;
				rx_shift <= {rx_sync[2], rx_shift[7:1]};
				rx_bits  <= rx_bits + 3'd1;
				if (rx_bits == 3'd7) rx_state <= 2'd3;
			end

			2'd3: if (rx_cnt != 0) begin
				rx_cnt <= rx_cnt - 16'd1;
			end else begin
				rx_push  <= rx_sync[2];                     // drop bytes with a bad stop bit
				rx_state <= 2'd0;
			end
		endcase

		if (rx_push) begin
			if (rx_count[10])
				rx_over <= 1'b1;
			else
				rx_wp <= rx_wp + 11'd1;
		end

		if (uart_data_rd & rx_avail)
			rx_rp <= rx_rp + 11'd1;

		if (uart_stat_rd)
			rx_over <= 1'b0;

		if (~rst_n) begin
			rx_wp   <= 11'd0;
			rx_rp   <= 11'd0;
			rx_over <= 1'b0;
		end
	end

	dpram #(.addr_width(10), .data_width(8)) rx_fifo (
		.clock     (clk),

		.address_a (rx_wp[9:0]),
		.data_a    (rx_shift),
		.wren_a    (rx_push & ~rx_count[10]),

		.address_b (rx_rp[9:0]),
		.q_b       (rx_q)
	);

	wire [15:0] uart_stat = {12'd0, rx_over, rx_avail, ~tx_busy & (tx_count == 0), tx_full};

	// ---------------------------------------------------------------------------------------------
	// ROM paging and write enable. Each page map word applies as written, so software that
	// banks without our BIOS can change windows 4 and 5 alone.

	reg  [2:0] page_sel;

	always @(posedge clk) begin
		if (!rst_n || ~enable) begin
			rom_pages <= 24'h543210;
			rom_we    <= 1'b0;
			rom_flat  <= 1'b0;
			page_sel  <= 3'd7;
		end else if (reg_wr) begin
			case (reg_off)
				12'h014: begin
					rom_pages[23:16] <= wdata[7:0];
					rom_flat         <= 1'b1;
				end
				12'h016: begin
					rom_pages[15:0] <= wdata;
					rom_flat        <= 1'b1;
				end
				12'h02E: begin
					rom_we <= wdata[0];
					if (wdata[0]) rom_flat <= 1'b1;
				end
				12'h030: page_sel <= (wdata > 16'd5) ? 3'd7 : wdata[2:0];
				12'h032: if (page_sel < 3'd6) begin
					rom_pages[{page_sel, 2'b00} +: 4] <= wdata[3:0];
					rom_flat <= 1'b1;
				end
				default: ;
			endcase
		end
	end

	// ---------------------------------------------------------------------------------------------
	// Sector interrupt for GPU reads: set as a transfer finishes while enabled, cleared by any
	// write to the control register, so each sector gives Jerry a new rising edge.

	reg irq_en = 1'b0;

	always @(posedge clk) begin
		if (!rst_n || ~enable) begin
			irq_en <= 1'b0;
			irq    <= 1'b0;
		end else begin
			if (reg_wr & (reg_off == 12'h034)) begin
				irq_en <= wdata[0];
				irq    <= sd_done & wdata[0];
			end else if (sd_done & irq_en) begin
				irq    <= 1'b1;
			end
		end
	end

	// ---------------------------------------------------------------------------------------------
	// Cart serial for GD_GetCartSerial: 16 bytes from the chip ID, the two states of an xorshift64
	// run after its 4th and 8th steps. Write the word number to $F16036, read the word at $F16038.

	reg  [127:0] serial = 128'd0;
	reg   [63:0] ser_x = 64'd0;
	reg   [63:0] ser_seed = 64'd0;
	reg    [3:0] ser_step = 4'd0;
	reg          ser_have = 1'b0;
	reg    [2:0] serial_idx = 3'd0;
	wire  [63:0] ser_x1 = ser_x ^ (ser_x << 13);
	wire  [63:0] ser_x2 = ser_x1 ^ (ser_x1 >> 7);
	wire  [63:0] ser_x3 = ser_x2 ^ (ser_x2 << 17);

	always @(posedge clk) begin
		if (serial_valid & (~ser_have | (serial_seed != ser_seed))) begin
			ser_have <= 1'b1;
			ser_seed <= serial_seed;
			ser_x    <= serial_seed ^ 64'h4D69535465724744;     // mixed with "MiSTerGD"
			ser_step <= 4'd0;
		end else if (ser_step != 4'd8) begin
			ser_x    <= ser_x3;
			ser_step <= ser_step + 4'd1;
			if (ser_step == 4'd3) serial[127:64] <= ser_x3;
			if (ser_step == 4'd7) serial[63:0]   <= ser_x3;
		end

		if (reg_wr & (reg_off == 12'h036))
			serial_idx <= wdata[2:0];
	end

	// ---------------------------------------------------------------------------------------------
	// BIOS extension ROM, 16-bit words from $F16000; the first 64 bytes sit under the registers.

	wire [15:0] ext_q;

	spram_sz #(
		.addr_width    (9),
		.data_width    (16),
		.numwords      (512),
		.mem_init_file ("rtl/gdbios/gdext.mif"),
		.mem_name      ("GDEX")
	) ext_rom (
		.clock   (clk),
		.address (addr[9:1]),
		.q       (ext_q)
	);

	// ---------------------------------------------------------------------------------------------
	// Console reset request, held long enough for the reset chain to see it.

	reg [15:0] reset_cnt = 16'd0;

	always @(posedge clk) begin
		if (reg_wr & (reg_off == 12'h026) & (wdata[15:8] == 8'h52))
			reset_cnt <= 16'hFFFF;
		else if (reset_cnt != 0)
			reset_cnt <= reset_cnt - 16'd1;
	end

	assign reset_req = reset_cnt != 0;

	// ---------------------------------------------------------------------------------------------
	// Register reads.

	reg [15:0] rdata_r;

	assign rdata = win_sel ? {ram_hi_a, ram_lo_a} : rom_sel ? ext_q : rdata_r;

	always @(posedge clk) begin
		old_cs     <= cs;
		old_addr   <= addr[11:1];
		old_wr     <= wr;
		old_strobe <= wr_strobe;
		wr_age     <= (wr_strobe & ~acc_start) ? wr_age + {1'b0, wr_age != 2'd2} : {1'b0, wr_strobe};
		wr_done    <= ~acc_start & cs & (wr_done | wr_take);

		if (reg_wr & (reg_off == 12'h024))
			led <= wdata[0];

		if (reg_rd) begin
			case (reg_off)
				12'h010: rdata_r <= lba_hi;
				12'h012: rdata_r <= sd_lba[15:0];
				12'h014: rdata_r <= {8'd0, rom_pages[23:16]};
				12'h016: rdata_r <= rom_pages[15:0];
				12'h018: rdata_r <= size_sectors[31:16];
				12'h01A: rdata_r <= size_sectors[15:0];
				12'h01C: rdata_r <= sd_stat;
				12'h020: rdata_r <= {rx_avail, 7'd0, rx_avail ? rx_q : 8'h00};
				12'h022: rdata_r <= uart_stat;
				12'h028: rdata_r <= 16'h4D47;
				12'h02A: rdata_r <= 16'h0002;
				12'h02E: rdata_r <= {15'd0, rom_we};
				12'h034: rdata_r <= {14'd0, irq, irq_en};
				12'h038: rdata_r <= serial[8'd127 - {serial_idx, 4'd0} -: 16];
				default: ;
			endcase
		end

		if (!rst_n || ~enable) begin
			rdata_r       <= 16'h0000;
			sync_bit3     <= 1'b0;
			xfer_active   <= 1'b0;
			xfer_phase    <= 1'b0;
			xfer_word     <= 16'h0000;
			xfer_idx      <= 4'd0;
			download_mode <= 1'b0;
			download_ptr  <= 16'h0000;
			old_cs        <= 1'b0;
			led           <= 1'b0;
		end else begin
			if (cycle_start) begin

				// The sync bit seems to follow a specific handshake dance and not just toggle on every access.
				if (wr) begin
					if (addr_cmd) begin
						if (wdata == 16'h0010) sync_bit3 <= 1'b0;
						if (wdata == 16'h0011) sync_bit3 <= 1'b1;
						if (wdata == 16'h0000) sync_bit3 <= 1'b0;
					end

					if (addr_data) begin
						if (!download_mode) begin
							// Start a new XFER16 on first DATA write.
							if (!xfer_active) begin
								xfer_word   <= xfer_response(xfer_idx);
								xfer_active <= 1'b1;
								xfer_phase  <= 1'b0;
							end
							// Second DATA write in XFER16 (echo hi<<8) is ignored.
						end
						// In download mode, DATA writes are chunk counters; ignore.
					end
				end

				if (rd) begin
					if (addr_cmd) begin
						rdata_r <= cmd_status;
					end else if (addr_data || addr_base) begin
						rdata_r <= 16'h0000;
					end else if (addr_data8) begin
						if (!download_mode) begin
							if (xfer_active && !xfer_phase) begin
								rdata_r    <= {8'h00, xfer_word[15:8]};
								xfer_phase <= 1'b1;
							end else if (xfer_active && xfer_phase) begin
								rdata_r     <= {8'h00, xfer_word[7:0]};
								xfer_active <= 1'b0;
								xfer_phase  <= 1'b0;

								if (xfer_idx == 4'd6) begin
									download_mode <= 1'b1;
									download_ptr  <= 16'h0000;
								end
								xfer_idx <= xfer_idx + 4'd1;
							end else begin
								rdata_r <= 16'h0000;
							end
						end else begin
							if (download_ptr < BLOB_BYTES)
								rdata_r <= {8'h00, blob_q};
							else
								rdata_r <= 16'h0000;

							if (download_ptr < BLOB_BYTES)
								download_ptr <= download_ptr + 16'd1;
						end
					end
				end
			end
		end
	end
endmodule
