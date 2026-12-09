// Keypad popup on the analog sticks. The right stick picks 1-9 from a 3x3
// grid and the left stick picks *, 0 or #. Holding a zone for HOLD_CYCLES
// presses its key for PRESS_CYCLES; the stick must then sit centred for
// RECENTER_CYCLES before it opens again. Popups are drawn centred.
module numstick
#(
	parameter int HOLD_CYCLES        = 53000000,
	parameter int PRESS_CYCLES       = 7950000,
	parameter int RECENTER_CYCLES    = 2120000,
	parameter int DEADZONE           = 16,
	parameter int GRID_THRESHOLD     = 48,
	parameter int DEFAULT_ACTIVE_W   = 640,
	parameter int DEFAULT_ACTIVE_H   = 240,
	parameter int CELL_W             = 56,
	parameter int CELL_H             = 24,
	parameter int CELL_GAP           = 2,
	parameter int BOX_PAD            = 8,
	parameter int STACK_GAP          = 8,
	parameter int BORDER_THICKNESS   = 2
)
(
	input  logic             clk_sys,
	input  logic             ce_pix,
	input  logic             reset,
	input  logic             enable,
	input  logic             hblank,
	input  logic             vblank,
	input  logic       [7:0] in_r,
	input  logic       [7:0] in_g,
	input  logic       [7:0] in_b,
	input  logic signed [7:0] stick_l_x,
	input  logic signed [7:0] stick_l_y,
	input  logic signed [7:0] stick_r_x,
	input  logic signed [7:0] stick_r_y,
	output logic      [11:0] keypad_press,
	output logic       [7:0] out_r,
	output logic       [7:0] out_g,
	output logic       [7:0] out_b
);

	localparam logic [3:0] NONE = 4'hF;

	localparam int GLYPH_W     = 8;
	localparam int GLYPH_H     = 8;
	localparam int PITCH_X     = CELL_W + CELL_GAP;
	localparam int PITCH_Y     = CELL_H + CELL_GAP;
	localparam int GRID_W      = (3 * CELL_W) + (2 * CELL_GAP);
	localparam int GRID_H      = (3 * CELL_H) + (2 * CELL_GAP);
	localparam int BOX_W       = GRID_W + (2 * BOX_PAD);
	localparam int BOX_H_RIGHT = GRID_H + (2 * BOX_PAD);
	localparam int BOX_H_LEFT  = CELL_H + (2 * BOX_PAD);
	localparam int LEFT_DROP   = BOX_H_RIGHT + STACK_GAP;
	localparam int GLYPH_X_OFF = (CELL_W - GLYPH_W) >> 1;
	localparam int GLYPH_Y_OFF = (CELL_H - GLYPH_H) >> 1;

`ifndef FAST_COMPILE2

	// Right: 0-8 row-major from up-left. Left: 0-2 by x alone.
	function automatic logic [3:0] stick_zone
	(
		input logic signed [7:0] x,
		input logic signed [7:0] y,
		input logic              grid
	);
		logic [3:0] col, row;
		begin
			col = (x <= -GRID_THRESHOLD) ? 4'd0 : (x >= GRID_THRESHOLD) ? 4'd2 : 4'd1;
			row = (y <= -GRID_THRESHOLD) ? 4'd0 : (y >= GRID_THRESHOLD) ? 4'd2 : 4'd1;
			if ((x >= -DEADZONE) && (x <= DEADZONE) && (y >= -DEADZONE) && (y <= DEADZONE))
				stick_zone = NONE;
			else
				stick_zone = grid ? (row << 1) + row + col : col;
		end
	endfunction

	// 8x8 glyphs, top row first: 0-9, then * and #
	function automatic logic [7:0] font_row(input logic [3:0] glyph, input logic [2:0] row);
		logic [55:0] rows;
		begin
			case (glyph)
				4'd0:    rows = 56'h3C_66_6E_76_66_66_3C;
				4'd1:    rows = 56'h18_38_18_18_18_18_3C;
				4'd2:    rows = 56'h3C_66_06_0C_18_30_7E;
				4'd3:    rows = 56'h3C_66_06_1C_06_66_3C;
				4'd4:    rows = 56'h0C_1C_3C_6C_7E_0C_0C;
				4'd5:    rows = 56'h7E_60_7C_06_06_66_3C;
				4'd6:    rows = 56'h1C_30_60_7C_66_66_3C;
				4'd7:    rows = 56'h7E_66_06_0C_18_18_18;
				4'd8:    rows = 56'h3C_66_66_3C_66_66_3C;
				4'd9:    rows = 56'h3C_66_66_3E_06_0C_38;
				4'd10:   rows = 56'h00_66_3C_FF_3C_66_00;
				4'd11:   rows = 56'h24_24_7E_24_7E_24_24;
				default: rows = 56'd0;
			endcase
			font_row = (row == 3'd7) ? 8'h00 : rows[8'd55 - {row, 3'd0} -: 8];
		end
	endfunction

	function automatic logic [7:0] quarter(input logic [7:0] c);
		quarter = c >> 2;
	endfunction

	function automatic logic [7:0] three_quarters(input logic [7:0] c);
		three_quarters = (c >> 1) + (c >> 2);
	endfunction

	function automatic logic [7:0] seven_eighths(input logic [7:0] c);
		seven_eighths = (c >> 1) + (c >> 2) + (c >> 3);
	endfunction

	//////////////////////////////  STICKS  //////////////////////////////

	wire [3:0] right_raw = stick_zone(stick_r_x, stick_r_y, 1'b1);
	wire [3:0] left_raw  = stick_zone(stick_l_x, stick_l_y, 1'b0);

	logic       right_open, left_open;
	logic [3:0] right_zone, left_zone;
	logic       right_pressing, left_pressing;
	logic [3:0] right_key, left_key;

	numstick_stick #(
		.HOLD_CYCLES     (HOLD_CYCLES),
		.PRESS_CYCLES    (PRESS_CYCLES),
		.RECENTER_CYCLES (RECENTER_CYCLES),
		.CENTER_ZONE     (4'd4)
	) right_stick
	(
		.clk_sys  (clk_sys),
		.reset    (reset),
		.enable   (enable),
		.zone_raw (right_raw),
		.open     (right_open),
		.zone     (right_zone),
		.pressing (right_pressing),
		.key      (right_key)
	);

	numstick_stick #(
		.HOLD_CYCLES     (HOLD_CYCLES),
		.PRESS_CYCLES    (PRESS_CYCLES),
		.RECENTER_CYCLES (RECENTER_CYCLES),
		.CENTER_ZONE     (4'd1)
	) left_stick
	(
		.clk_sys  (clk_sys),
		.reset    (reset),
		.enable   (enable),
		.zone_raw (left_raw),
		.open     (left_open),
		.zone     (left_zone),
		.pressing (left_pressing),
		.key      (left_key)
	);

	// Digits 1-9 are bits 0-8; 0, * and # are bits 9, 10 and 11
	wire [11:0] left_bit = (left_key == 4'd0) ? 12'h400 : (left_key == 4'd1) ? 12'h200 : 12'h800;

	assign keypad_press = (right_pressing ? (12'h001 << right_key) : 12'h000)
	                    | (left_pressing  ? left_bit : 12'h000);

	///////////////////////////////  RASTER  //////////////////////////////

	logic [9:0] pix_x;
	logic [9:0] pix_y;
	logic       old_hblank;
	logic       old_vblank;
	logic [9:0] line_w_max;
	logic [9:0] active_w;
	logic [9:0] active_h;

	wire frame_start = old_vblank && !vblank;
	wire line_start  = old_hblank && !hblank;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			pix_x <= 10'd0;
			pix_y <= 10'd0;
			old_hblank <= 1'b1;
			old_vblank <= 1'b1;
			line_w_max <= DEFAULT_ACTIVE_W[9:0];
			active_w <= DEFAULT_ACTIVE_W[9:0];
			active_h <= DEFAULT_ACTIVE_H[9:0];
		end else if (ce_pix) begin
			old_hblank <= hblank;
			old_vblank <= vblank;

			if (frame_start) begin
				active_w <= (line_w_max != 10'd0) ? line_w_max : DEFAULT_ACTIVE_W[9:0];
				active_h <= (pix_y != 10'd0) ? pix_y : DEFAULT_ACTIVE_H[9:0];
				line_w_max <= 10'd0;
				pix_x <= 10'd0;
				pix_y <= 10'd0;
			end else if (line_start) begin
				if (pix_x > line_w_max) line_w_max <= pix_x;
				pix_x <= 10'd0;
				if (!vblank) pix_y <= pix_y + 10'd1;
			end else if (!hblank && !vblank) begin
				pix_x <= pix_x + 10'd1;
			end
		end
	end

	////////////////////////////////  DRAW  ///////////////////////////////

	wire show_right = enable && right_open;
	wire show_left  = enable && left_open;

	// Top-left corner of each grid on screen. The boxes stack centred, the
	// right stick's on top.
	wire [11:0] stack_h = (show_right ? BOX_H_RIGHT[11:0] : 12'd0)
	                    + ((show_right && show_left) ? STACK_GAP[11:0] : 12'd0)
	                    + (show_left ? BOX_H_LEFT[11:0] : 12'd0);
	wire [11:0] box_x2  = {2'b00, active_w} - BOX_W[11:0];
	wire [11:0] box_y2  = {2'b00, active_h} - stack_h;

	logic [11:0] grid_x, grid_y_right, grid_y_left;

	always_ff @(posedge clk_sys) begin
		grid_x       <= {box_x2[11], box_x2[11:1]} + BOX_PAD[11:0];
		grid_y_right <= {box_y2[11], box_y2[11:1]} + BOX_PAD[11:0];
		grid_y_left  <= {box_y2[11], box_y2[11:1]} + BOX_PAD[11:0] + (show_right ? LEFT_DROP[11:0] : 12'd0);
	end

	// Pixel position from each grid's top-left corner
	wire signed [11:0] gx       = {2'b00, pix_x} - grid_x;
	wire signed [11:0] gy_right = {2'b00, pix_y} - grid_y_right;
	wire signed [11:0] gy_left  = {2'b00, pix_y} - grid_y_left;

	typedef enum logic [2:0] {PASS, PANEL, LINE, GLYPH, HOT_RIGHT, HOT_LEFT} paint_t;
	paint_t paint, paint_q;

	always_comb begin : classify
		logic              on_right, on_left, in_box, in_grid, in_cell, hot, glyph_on;
		logic              col_hit, row_hit, gx_on, gy_on;
		logic signed [11:0] gy;
		logic [1:0]        col, row;
		logic [2:0]        gcol, grow;
		logic [3:0]        cell_idx, glyph;
		logic [7:0]        bits;
		int                start;

		on_right = show_right && (gy_right >= -BOX_PAD) && (gy_right < GRID_H + BOX_PAD);
		on_left  = show_left  && (gy_left  >= -BOX_PAD) && (gy_left  < CELL_H + BOX_PAD);
		gy       = on_right ? gy_right : gy_left;
		in_box   = (on_right || on_left) && (gx >= -BOX_PAD) && (gx < GRID_W + BOX_PAD);
		in_grid  = (gx >= 0) && (gx < GRID_W) && (gy >= 0) && (gy < (on_right ? GRID_H : CELL_H));

		// Find the cell and the glyph pixel inside it, one axis at a time
		start   = 0;
		col_hit = 1'b0;
		col     = 2'd0;
		gx_on   = 1'b0;
		gcol    = 3'd0;
		row_hit = 1'b0;
		row     = 2'd0;
		gy_on   = 1'b0;
		grow    = 3'd0;
		for (int i = 0; i < 3; i++) begin
			if ((gx >= i * PITCH_X) && (gx < (i * PITCH_X) + CELL_W)) begin
				start   = (i * PITCH_X) + GLYPH_X_OFF;
				col_hit = 1'b1;
				col     = i[1:0];
				gx_on   = (gx >= start) && (gx < start + GLYPH_W);
				gcol    = gx[2:0] - start[2:0];
			end
			if ((gy >= i * PITCH_Y) && (gy < (i * PITCH_Y) + CELL_H)) begin
				start   = (i * PITCH_Y) + GLYPH_Y_OFF;
				row_hit = 1'b1;
				row     = i[1:0];
				gy_on   = (gy >= start) && (gy < start + GLYPH_H);
				grow    = gy[2:0] - start[2:0];
			end
		end

		in_cell  = col_hit && row_hit && (on_right || (row == 2'd0));
		cell_idx = ({row, 1'b0} + row) + col;
		hot      = on_right ? (cell_idx == right_zone) : ({2'b00, col} == left_zone);
		glyph    = on_right ? cell_idx + 4'd1 : (col == 2'd0) ? 4'd10 : (col == 2'd1) ? 4'd0 : 4'd11;
		bits     = font_row(glyph, grow);
		glyph_on = in_cell && gx_on && gy_on && bits[3'd7 - gcol];

		if (!in_box)                  paint = PASS;
		else if (glyph_on)            paint = GLYPH;
		else if (in_cell && hot)      paint = on_right ? HOT_RIGHT : HOT_LEFT;
		else if (in_grid && !in_cell) paint = LINE;
		else                          paint = PANEL;
	end

	// Settles a clock after pix_x moves, long before the next ce_pix samples it
	always_ff @(posedge clk_sys) paint_q <= paint;

	// Each paint adds a scaled colour to a quarter of the picture, or to an
	// eighth of it under a lit cell
	logic [23:0] tint;

	always_comb begin
		case (paint_q)
			PANEL:     tint = {quarter(8'h20), quarter(8'h24), quarter(8'h30)};
			LINE:      tint = {three_quarters(8'hE8), three_quarters(8'hE8), three_quarters(8'hE8)};
			GLYPH:     tint = {three_quarters(8'hFF), three_quarters(8'hFC), three_quarters(8'hE0)};
			HOT_RIGHT: tint = {seven_eighths(8'h40), seven_eighths(8'hD8), seven_eighths(8'h50)};
			HOT_LEFT:  tint = {seven_eighths(8'h48), seven_eighths(8'hA8), seven_eighths(8'hF0)};
			default:   tint = 24'd0;
		endcase
	end

	wire lit = (paint_q == HOT_RIGHT) || (paint_q == HOT_LEFT);

	assign out_r = (paint_q == PASS) ? in_r : (lit ? in_r >> 3 : in_r >> 2) + tint[23:16];
	assign out_g = (paint_q == PASS) ? in_g : (lit ? in_g >> 3 : in_g >> 2) + tint[15:8];
	assign out_b = (paint_q == PASS) ? in_b : (lit ? in_b >> 3 : in_b >> 2) + tint[7:0];
`else
	assign out_r = in_r;
	assign out_g = in_g;
	assign out_b = in_b;
	assign keypad_press = 'h0;
`endif
endmodule

// One stick's popup: opens when the stick leaves centre and presses the
// zone held for HOLD_CYCLES.
module numstick_stick
#(
	parameter int         HOLD_CYCLES     = 1,
	parameter int         PRESS_CYCLES    = 1,
	parameter int         RECENTER_CYCLES = 1,
	parameter logic [3:0] CENTER_ZONE     = 4'd0    // lit while the stick is centred
)
(
	input  logic       clk_sys,
	input  logic       reset,
	input  logic       enable,
	input  logic [3:0] zone_raw,
	output logic       open,
	output logic [3:0] zone,
	output logic       pressing,
	output logic [3:0] key
);

	localparam logic [3:0] NONE = 4'hF;
	localparam int LONGER  = (HOLD_CYCLES > PRESS_CYCLES) ? HOLD_CYCLES : PRESS_CYCLES;
	localparam int LONGEST = (LONGER > RECENTER_CYCLES) ? LONGER : RECENTER_CYCLES;

	logic                         armed;
	logic [3:0]                   held;
	logic [$clog2(LONGEST+1)-1:0] ctr;     // press, recenter or hold time; never two at once

	assign zone = (open && (zone_raw == NONE)) ? CENTER_ZONE : zone_raw;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			armed    <= 1'b1;
			open     <= 1'b0;
			pressing <= 1'b0;
			held     <= NONE;
			key      <= NONE;
			ctr      <= '0;
		end else if (pressing) begin
			if (ctr >= PRESS_CYCLES - 1) begin
				pressing <= 1'b0;
				ctr      <= '0;
			end else begin
				ctr <= ctr + 1'd1;
			end
		end else if (!enable) begin
			armed <= 1'b1;
			open  <= 1'b0;
			held  <= NONE;
			ctr   <= '0;
		end else if (!armed) begin
			// re-arm once the stick has stayed centred
			if (zone_raw != NONE) begin
				ctr <= '0;
			end else if (ctr >= RECENTER_CYCLES - 1) begin
				armed <= 1'b1;
				ctr   <= '0;
			end else begin
				ctr <= ctr + 1'd1;
			end
		end else if (!open) begin
			if (zone_raw != NONE) begin
				open <= 1'b1;
				held <= zone_raw;
				ctr  <= 1'd1;
			end
		end else if (zone != held) begin
			held <= zone;
			ctr  <= 1'd1;
		end else if (ctr >= HOLD_CYCLES - 1) begin
			pressing <= 1'b1;
			key      <= zone;
			open     <= 1'b0;
			held     <= NONE;
			armed    <= 1'b0;
			ctr      <= '0;
		end else begin
			ctr <= ctr + 1'd1;
		end
	end

endmodule
