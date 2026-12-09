
// The console writes a register number on col_n and reads six active-low
// bits back on row_n (B0, B1, JOY11..JOY8 = row_n[0..5]):
//
//   col_n  register   row_n
//   0100   status     {11111, ~ready}
//   0101   data low   ~code[5:0]
//   0110   data high  {1111, ~code[7:6]}
//   1000   ack        idle; entering this select drops the code
//
// It mostly just shifts in ASCII, 08 backspace, 0D enter, 0E-11 up/down/left/right.

module jag_keyboard
(
	input             clk,
	input             reset,
	input             enable,

	input      [10:0] ps2_key,

	input       [3:0] col_n,
	output            active,
	output      [5:0] row_n
);

localparam SEL_STATUS = 4'b0100;
localparam SEL_LOW    = 4'b0101;
localparam SEL_HIGH   = 4'b0110;
localparam SEL_ACK    = 4'b1000;

// {unshifted, shifted} ASCII for a PS/2 set 2 key, {extended, scancode}
function [15:0] key_ascii;
	input [8:0] key;
	begin
		case (key)
			9'h01C: key_ascii = "aA";  9'h032: key_ascii = "bB";  9'h021: key_ascii = "cC";
			9'h023: key_ascii = "dD";  9'h024: key_ascii = "eE";  9'h02B: key_ascii = "fF";
			9'h034: key_ascii = "gG";  9'h033: key_ascii = "hH";  9'h043: key_ascii = "iI";
			9'h03B: key_ascii = "jJ";  9'h042: key_ascii = "kK";  9'h04B: key_ascii = "lL";
			9'h03A: key_ascii = "mM";  9'h031: key_ascii = "nN";  9'h044: key_ascii = "oO";
			9'h04D: key_ascii = "pP";  9'h015: key_ascii = "qQ";  9'h02D: key_ascii = "rR";
			9'h01B: key_ascii = "sS";  9'h02C: key_ascii = "tT";  9'h03C: key_ascii = "uU";
			9'h02A: key_ascii = "vV";  9'h01D: key_ascii = "wW";  9'h022: key_ascii = "xX";
			9'h035: key_ascii = "yY";  9'h01A: key_ascii = "zZ";

			9'h016: key_ascii = "1!";  9'h01E: key_ascii = "2@";  9'h026: key_ascii = "3#";
			9'h025: key_ascii = "4$";  9'h02E: key_ascii = "5%";  9'h036: key_ascii = "6^";
			9'h03D: key_ascii = "7&";  9'h03E: key_ascii = "8*";  9'h046: key_ascii = "9(";
			9'h045: key_ascii = "0)";

			9'h00E: key_ascii = "`~";  9'h04E: key_ascii = "-_";  9'h055: key_ascii = "=+";
			9'h054: key_ascii = "[{";  9'h05B: key_ascii = "]}";  9'h05D: key_ascii = "\\|";
			9'h04C: key_ascii = ";:";  9'h052: key_ascii = "'\""; 9'h041: key_ascii = ",<";
			9'h049: key_ascii = ".>";  9'h04A: key_ascii = "/?";  9'h029: key_ascii = "  ";

			// Keypad
			9'h070: key_ascii = "00";  9'h069: key_ascii = "11";  9'h072: key_ascii = "22";
			9'h07A: key_ascii = "33";  9'h06B: key_ascii = "44";  9'h073: key_ascii = "55";
			9'h074: key_ascii = "66";  9'h06C: key_ascii = "77";  9'h075: key_ascii = "88";
			9'h07D: key_ascii = "99";  9'h071: key_ascii = "..";  9'h079: key_ascii = "++";
			9'h07B: key_ascii = "--";  9'h07C: key_ascii = "**";  9'h14A: key_ascii = "//";

			9'h066: key_ascii = 16'h0808;   // Backspace
			9'h05A: key_ascii = 16'h0D0D;   // Enter
			9'h15A: key_ascii = 16'h0D0D;   // Keypad Enter
			9'h175: key_ascii = 16'h0E0E;   // Up
			9'h172: key_ascii = 16'h0F0F;   // Down
			9'h16B: key_ascii = 16'h1010;   // Left
			9'h174: key_ascii = 16'h1111;   // Right
			default: key_ascii = 16'h0000;
		endcase
	end
endfunction

reg  [7:0] fifo [0:7];
reg  [2:0] wr_ptr;
reg  [2:0] rd_ptr;
reg  [3:0] count;
reg  [3:0] col_prev;
reg        ps2_stb_prev;
reg        shift_l;
reg        shift_r;
reg        caps;

wire       ready = (count != 4'd0);
wire [7:0] code  = fifo[rd_ptr];

// Caps Lock flips case for letters only.
wire [15:0] pair    = key_ascii(ps2_key[8:0]);
wire        letter  = (pair[15:8] >= "a") && (pair[15:8] <= "z");
wire        upper   = (shift_l | shift_r) ^ (caps & letter);
wire  [7:0] typed   = upper ? pair[7:0] : pair[15:8];

wire        key_stb = (ps2_key[10] != ps2_stb_prev);
wire        push    = enable && key_stb && ps2_key[9] && (typed != 8'h00) && (count != 4'd8);
wire        pop     = enable && (col_n == SEL_ACK) && (col_prev != SEL_ACK) && ready;

always @(posedge clk) begin
	ps2_stb_prev <= ps2_key[10];
	col_prev     <= col_n;

	if (key_stb) begin
		case (ps2_key[8:0])
			9'h012: shift_l <= ps2_key[9];
			9'h059: shift_r <= ps2_key[9];
			9'h058: if (ps2_key[9]) caps <= ~caps;
			default: ;
		endcase
	end

	if (push) begin
		fifo[wr_ptr] <= typed;
		wr_ptr       <= wr_ptr + 3'd1;
	end
	if (pop)
		rd_ptr <= rd_ptr + 3'd1;
	if (push && !pop)
		count <= count + 4'd1;
	else if (pop && !push)
		count <= count - 4'd1;

	if (reset || !enable) begin
		wr_ptr  <= 3'd0;
		rd_ptr  <= 3'd0;
		count   <= 4'd0;
		shift_l <= 1'b0;
		shift_r <= 1'b0;
		caps    <= 1'b0;
	end
end

assign active = enable && (col_n == SEL_STATUS || col_n == SEL_LOW ||
                           col_n == SEL_HIGH   || col_n == SEL_ACK);

assign row_n = (col_n == SEL_STATUS) ? {5'b11111, ~ready}   :
               (col_n == SEL_LOW)    ? ~code[5:0]           :
               (col_n == SEL_HIGH)   ? {4'b1111, ~code[7:6]} :
                                       6'b111111;

endmodule
