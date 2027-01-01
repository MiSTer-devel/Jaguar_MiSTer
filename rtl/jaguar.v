module jaguar #(
	parameter SYS_CLK_HZ = 106363636
) (
	input               xresetl_in,
	input               cold_reset,

	input               sys_clk,

	output      [9:0]   dram_a,
	output              dram_ras_n,
	output              dram_cas_n,
	output      [3:0]   dram_oe_n,
	output      [3:0]   dram_uw_n,
	output      [3:0]   dram_lw_n,
	output      [63:0]  dram_d,
	input       [63:0]  dram_q,
	input       [3:0]   dram_oe,
	input               ram_rdy,
//	output              dram_go,
	output              dram_go_rd,
	output reg          dram_rd_hi,  // with dram_go_rd: only data bits 63:32 are wanted
	output reg          dram_rd_all, // with dram_go_rd: data bits of both halves are wanted
	input               dram_late_en, // dram_late is dram_q[63:32] of such a read, a clock early
	input       [31:0]  dram_late,
	output              dram_rw,
	output      [23:0]  dram_addr,
	output      [7:0]   dram_be,
	output              dram_startwep,
//	output              dram_startwe,
	output      [10:3]  dram_addrp,

	output      [23:0]  abus_out,      // Main external address bus output, used for OS ROM (BIOS), cart, etc. Lower 3 bits are masked.

	output              os_rom_ce_n,
	input       [7:0]   os_rom_q,

	output              cart_ce_n,
	output      [1:0]   cart_oe,
	input       [31:0]  cart_q,

	output       [9:0]  cart_bram_addr,
	output      [15:0]  cart_bram_data,
	input       [15:0]  cart_bram_q,
	output              cart_bram_wr,
	output       [9:0]  cd_bram_addr,
	output      [15:0]  cd_bram_data,
	input       [15:0]  cd_bram_q,
	output              cd_bram_wr,

	output              vga_vs,
	output              vga_hs,
	output              hblank,
	output              vblank,
	output              interlaced,
	output      [7:0]   vga_r,
	output      [7:0]   vga_g,
	output      [7:0]   vga_b,

	output      [15:0]  aud_16_l,
	output      [15:0]  aud_16_r,

	input               xwaitl,        // Assert (LOW) to pause cart ROM reading until the data is ready!

	output              vid_ce,

	input       [31:0]  joystick_0,
	input       [31:0]  joystick_1,
	input       [31:0]  joystick_2,
	input       [31:0]  joystick_3,
	input       [31:0]  joystick_4,
	input       [7:0]   analog_0,      // Unsigned 0..255 analog input
	input       [7:0]   analog_1,      // Unsigned 0..255 analog input
	input       [7:0]   analog_2,      // Unsigned 0..255 analog input
	input       [7:0]   analog_3,      // Unsigned 0..255 analog input
	input       [8:0]   spinner_0,
	input       [8:0]   spinner_1,
	input       [1:0]   spinner_speed,
	input               spinner_ena_1,
	input               spinner_ena_2,
	input               team_tap_port1,
	input               team_tap_port2,
	input       [1:0]   lightgun_mode,
	input       [1:0]   lightgun_crosshair,

	input       [24:0]  ps2_mouse,
	input       [10:0]  ps2_key,
	input               keyboard_port1,
	input               keyboard_port2,
	input               mouse_ena_1,
	input               mouse_ena_2,

	output              comlynx_tx,
	input               comlynx_rx,

	// External USER-port I2S override inputs (top-level selected).
	input               i2s_wired_override,
	input               i2s_wired_i2srxd,
	input               i2s_wired_sck,
	input               i2s_wired_ws,

	output              startcas,

// NOT_NETLIST
	input               auto_eeprom,
	output      [23:0]  addr_ch3,
	input       [9:0]   toc_addr,
	input      [15:0]   toc_data,
	input               toc_wr,
	input               toc_done,

	output      [29:0]  audbus_out,
	input       [63:0]  aud_in,
	input               audwaitl,
	output              aud_ce,
	input               aud_busy,
	input               aud_sess,
	input       [63:0]  cdg_in,
	input               force_music_cd,
	input               cd_en,
	input               cart_ee_en,  // a cartridge is in the slot
	input               cd_ex,
	input               cd_latency_en,
	output              cd_swap,
	output              b_override,
	input               dohacks,
	output              xvclk_o,
	output              overflow,
	output              underflow,
	output              errflow,
	output              unhandled,
	input               cd_valid,
	input               cd_sector2448,
	output              aud_16_eq,
	input               turbo,
	input               vintbugfix,
	input               olpbugfix,

	input               ddreq,

	output              m68k_clk,
	output [22:0]       m68k_addr,
	output [15:0]       m68k_bus_do,
	input [15:0]        m68k_di,
	input               gamedrive_enable,

	output       [31:0] gamedrive_sd_lba,
	output              gamedrive_sd_rd,
	output              gamedrive_sd_wr,
	input               gamedrive_sd_ack,
	input         [7:0] gamedrive_sd_buff_addr,
	input        [15:0] gamedrive_sd_buff_dout,
	output       [15:0] gamedrive_sd_buff_din,
	input               gamedrive_sd_buff_wr,
	input               gamedrive_img_mounted,
	input               gamedrive_img_readonly,
	input        [63:0] gamedrive_img_size,

	output              gamedrive_uart_txd,
	input               gamedrive_uart_rxd,
	output              gamedrive_led,
	output              gamedrive_reset_req,
	output              gamedrive_rom_we,
	output              gamedrive_rom_flat,
	input        [63:0] gamedrive_serial_seed,   // the FPGA's chip ID
	input               gamedrive_serial_valid,

	input               active_video,
	input               ntsc
);
assign xvclk_o = xvclk;

	wire [1:0] cart_oe_n;

assign cart_oe[0] = (~cart_oe_n[0] & ~cart_ce_n);
assign cart_oe[1] = (~cart_oe_n[1] & ~cart_ce_n);

wire d3a;
wire d3b;
wire [7:0] we;
wire startwe;
wire startwep;
assign dram_go_rd = d3a && !startwep && tlw;
//assign dram_go_rd = d3a && !ram_rdy && xrw_in;
//assign dram_go_wr = d3b && !xrw_in;
assign dram_rw = xrw_in;
assign dram_addr[23:0] = xa_in[23:0];
assign dram_be[7:0] = we[7:0];
assign dram_startwep = startwep;
wire [7:0] bmp_next;
always @(posedge sys_clk) if (ce_26_6_p2) begin
	dram_rd_hi  <= |bmp_next[7:4] && ~|bmp_next[3:0];
	dram_rd_all <= |bmp_next[7:4] && |bmp_next[3:0];
end

//wire os_rom_ce_n;
wire os_rom_oe_n;
wire os_rom_oe = (~os_rom_ce_n & ~os_rom_oe_n);	// os_rom_oe feeds back TO the core, to enable the internal drivers.

assign j_xserin = comlynx_rx;
assign comlynx_tx = j_xserout;

// Note: Turns out the custom chips use synchronous resets.
// So these clocks need to be left running during reset, else the core won't start up correctly the next time the HPS resets it. ElectronAsh.

reg [1:0] clkdiv = 2'd3;               // with ce_26_6_p3 set, p0 comes next

wire xpclk;                         // Processor (Tom & Jerry) Clock.
wire xvclk;                         // Video Clock.
wire tlw;                           // Transparent Latch Write?

reg xresetl = 1'b1;
reg rst_req = 1'b1;                 // a reset was asked for since the last release
reg rst_tlw = 1'b0;                 // a tlw has passed in this reset

reg ce_26_6_p0 = 0;
reg ce_26_6_p1 = 0;
reg ce_26_6_p2 = 0;
reg ce_26_6_p3 = 1;
wire [2:0] pix_ce_div;
reg [2:0] pix_ce_div_reg = 0;
wire pix_pp = ~|pix_ce_div_reg;

always @(posedge sys_clk) begin
	clkdiv <= clkdiv + 2'd1;
	ce_26_6_p0 <= &clkdiv[1:0];
	ce_26_6_p1 <= ce_26_6_p0;
	ce_26_6_p2 <= ce_26_6_p1;
	ce_26_6_p3 <= ce_26_6_p2;

	if (xvclk) begin
		if (pix_pp) begin
			pix_ce_div_reg <= |pix_ce_div[2:1] ? 1'b1 : pix_ce_div[0]; // Align the divider but don't allow it to go above 1 for filter/resolution purposes.
		end else begin
			pix_ce_div_reg <= pix_ce_div_reg - 1'd1;
		end
	end

	// Reset moves only on fixed phases, so the rotation never jumps: it falls into a p0 cycle
	// (reset-edge loads land on the xvclk edge) and rises into a p2 cycle (tlw comes first),
	// once the chips have seen a tlw in reset. A short request is held until then.
	if (~xresetl_in)
		rst_req <= 1'b1;
	if (xresetl & ce_26_6_p3 & rst_req) begin
		xresetl <= 1'b0;
		rst_tlw <= 1'b0;
	end
	if (~xresetl & ce_26_6_p3)
		rst_tlw <= 1'b1;
	if (~xresetl & ce_26_6_p1 & rst_tlw & xresetl_in) begin
		xresetl <= 1'b1;
		rst_req <= 1'b0;
		pix_ce_div_reg <= 0;
	end
end

assign xvclk = ce_26_6_p0;
assign tlw = ce_26_6_p3; // Transparent Latch Write. This really should just be negedge xvclk, but in our design we need it to be CE.
assign vid_ce = (xvclk & pix_pp);

// TOM

// TOM - Inputs
wire            xbgl;
wire    [1:0]   xdbrl;
wire            xlp;
wire            xdint;
wire            xtest;

// TOM - Bidirs
wire    [63:0]  xd_out;
wire    [63:0]  xd_oe;
wire    [63:0]  xd_in;
wire    [23:0]  xa_out;
wire    [23:0]  xa_oe;
wire    [23:0]  xa_in;
wire    [10:0]  xma_out;
wire    [10:0]  xma_oe;
wire    [10:0]  xma_in;
wire            xhs_out;
wire            xhs_oe;
wire            xhs_in;
wire            xvs_out;
wire            xvs_oe;
wire            xvs_in;
wire    [1:0]   xsiz_out;
wire    [1:0]   xsiz_oe;
wire    [1:0]   xsiz_in;
wire    [2:0]   xfc_out;
wire    [2:0]   xfc_oe;
wire    [2:0]   xfc_in;
wire            xrw_out;
wire            xrw_oe;
wire            xrw_in;
wire            xdreql_out;
wire            xdreql_oe;
wire            xdreql_in;
wire            xba_out;
wire            xba_oe;
wire            xba_in;
wire            xbrl_out;
wire            xbrl_oe;
wire            xbrl_in;
wire            tom_pp;

// TOM - Outputs
wire    [7:0]   xr;
wire    [7:0]   xg;
wire    [7:0]   xb;
wire            xinc;
wire    [2:0]   xoel;
wire    [2:0]   xmaska;
wire    [1:0]   xromcsl;
wire    [1:0]   xcasl;
wire            xdbgl;
wire            xexpl;
wire            xdspcsl;
wire    [7:0]   xwel;
wire    [1:0]   xrasl;
wire            xdtackl;
wire            xintl;

// TOM - Extra signals
wire            hs_o;
wire            hhs_o;
wire            vs_o;
wire            blank;

wire    [2:0]   den;
wire            aen;

// JERRY

// JERRY - Inputs
wire            j_xdspcsl;
wire            j_xpclkosc;
wire            j_xpclkin;
wire            j_xdbgl;
wire            j_xoel_0;
wire            j_xwel_0;
wire            j_xserin;
wire            j_xdtackl;
wire            j_xi2srxd;
wire    [1:0]   j_xeint;
wire            gamedrive_irq;
wire            j_xtest;
wire            j_xchrin;
wire            j_xresetil;

// JERRY - Bidirs
wire    [31:0]  j_xd_out;
wire    [31:0]  j_xd_oe;
wire    [31:0]  j_xd_in;
wire    [23:0]  j_xa_out;
wire    [23:0]  j_xa_oe;
wire    [23:0]  j_xa_in;
wire    [3:0]   j_xjoy_out;
wire    [3:0]   j_xjoy_oe;
wire    [3:0]   j_xjoy_in;
wire    [5:0]   j_xgpiol_out; // 4 and 5 included
wire    [3:0]   j_xgpiol_oe;
wire    [3:0]   j_xgpiol_in;
wire            j_xsck_out;
wire            j_xsck_oe;
wire            j_xsck_in;
wire            j_xws_out;
wire            j_xws_oe;
wire            j_xws_in;
wire            j_xvclk_out;
wire            j_xvclk_oe;
wire            j_xvclk_in;
wire    [1:0]   j_xsiz_out;
wire    [1:0]   j_xsiz_oe;
wire    [1:0]   j_xsiz_in;
wire            j_xrw_out;
wire            j_xrw_oe;
wire            j_xrw_in;
wire            j_xdreql_out;
wire            j_xdreql_oe;
wire            j_xdreql_in;

// JERRY - Outputs
wire    [1:0]   j_xdbrl;
wire            j_xint;
wire            j_xserout;
wire            j_xgpiol_4;
wire            j_xgpiol_5;
wire            j_xvclkdiv;
wire            j_xchrdiv;
wire            j_xpclkout;
wire            j_xpclkdiv;
wire            j_xresetl;
wire            j_xchrout;
wire    [1:0]   j_xrdac;
wire    [1:0]   j_xldac;
wire            j_xiordl;
wire            j_xiowrl;
wire            j_xi2stxd;
wire            j_xcpuclk;

// JERRY - Extra signals
wire            j_den;
wire            j_aen;
wire            j_ainen;
wire    [15:0]  snd_l;
wire    [15:0]  snd_r;

// Tristates / Busses
wire            rw;
wire    [1:0]   siz;
wire            dreql;
wire    [23:0]  abus;
wire    [63:0]  dbus;

// JOYSTICK INTERFACE
wire    [15:0]  joy;
wire    [7:0]   b;
reg             u374_clk_prev = 1'b1;
reg     [7:0]   u374_reg;
wire    [15:0]  joy_bus;
wire            joy_bus_oe;

// 68000
wire            fx68k_clk;
wire            fx68k_rst;
wire            fx68k_halt;
wire            fx68k_rw;
wire            fx68k_as_n;
wire            fx68k_lds_n;
wire            fx68k_uds_n;
wire            fx68k_e;
wire            fx68k_vma_n;
wire    [2:0]   fx68k_fc;
wire            fx68k_dtack_n;
wire            fx68k_vpa_n;
wire            fx68k_berr_n;
wire    [2:0]   fx68k_ipl_n;
wire    [15:0]  fx68k_dout;
wire    [15:0]  fx68k_din;
wire    [22:0]  fx68k_address;
wire            fx68k_bg_n;
wire            fx68k_br_n;
wire            fx68k_bgack_n;
wire    [23:0]  fx68k_byte_addr; // 24-bit address bus including the LSB set to 0
wire            fx68k_fc_z;
wire            fx68k_rw_z;
wire            fx68k_address_z;
wire            fx68k_data_z;

wire            fx68k_bus_en = ~fx68k_as_n & fx68k_bgack_n;
wire            fx68k_fc_en = turbo ? fx68k_bus_en : ~fx68k_fc_z;
// wire            fx68k_rw_en =  turbo ? fx68k_bus_en : ~fx68k_rw_z;
wire            fx68k_address_en =  turbo ? fx68k_bus_en : ~fx68k_address_z;
wire            fx68k_data_en = turbo ? (fx68k_bus_en & ~fx68k_rw) : ~fx68k_data_z;

// EEPROM
wire            cart_ee_cs;
wire            cart_ee_sk;
wire            cart_ee_di;
wire            cart_ee_do;
wire            cart_ee_do_oe;
wire     [9:0]  cart_ee_bram_addr;
wire    [15:0]  cart_ee_bram_data;
wire            cart_ee_bram_wr;
wire            cd_ee_cs;
wire            cd_ee_sk;
wire            cd_ee_di;
wire            cd_ee_do;
wire            cd_ee_do_oe;
wire     [9:0]  cd_ee_bram_addr;
wire    [15:0]  cd_ee_bram_data;
wire            cd_ee_bram_wr;

wire            refreq;
wire            obbreq;
wire    [1:0]   gbreq;
wire    [1:0]   bbreq;

// TOM - Inputs
assign xdbrl[0] = j_xdbrl[0];           // Requests the bus for the DSP
assign xdbrl[1] = (j_xdbrl[0] | xdbgl); // Small circuit on the mobo
assign xlp = b[0];                      // Light Pen -- connected to "b0"
assign xdint = j_xint;
assign xtest = 1'b0;                    // "test" pins on both Tom and Jerry are tied to GND on the Jag.

// JERRY - Inputs
assign j_xdspcsl = xdspcsl;
assign j_xpclkosc = xvclk;
assign j_xpclkin = j_xpclkout;
assign j_xdbgl = xdbgl;                 // Bus Grant from Tom
assign j_xoel_0 = xoel[0];              // Output Enable
assign j_xwel_0 = xwel[0];              // Write Enable

assign j_xdtackl = xdtackl;             // Data Acknowledge from Tom (also goes to the 68K)
//assign j_xi2srxd = 1'b1;                // (Async?) I2S receive
// External interrupt 0 is the cart slot's: Butch's or the GameDrive's.
assign j_xeint[0] = b_eint | gamedrive_irq;
assign j_xeint[1] = 1'b1;               // External Interrupt
assign j_xtest = 1'b0;                  // "test" pins on both Tom and Jerry are tied to GND on the Jag
assign j_xchrin = 1'b1;                 // Not used


// ADC (early revisions of the jaguar had an ADC for analog joysticks on the external data bus)
assign j_xgpiol_5 = j_xgpiol_out[5]; // Jerry's GPIO line 5 is connected to the ADC's output enable.
wire adc_oe = ~j_xgpiol_5 & ~j_xiordl;
wire adc_we = ~j_xgpiol_5 & ~j_xiowrl;
reg [7:0] adc_data = 8'd0;

always @(posedge sys_clk) begin
	if (adc_we) begin
		case (e_dbus[3:2])
			2'b00, 2'b10: begin
				case (e_dbus[1:0])
					2'b00: adc_data <= analog_0 < analog_1 ? 8'd0 : analog_0 - analog_1;
					2'b01: adc_data <= analog_1 < analog_0 ? 8'd0 : analog_1 - analog_0;
					2'b10: adc_data <= analog_2 < analog_3 ? 8'd0 : analog_2 - analog_3;
					2'b11: adc_data <= analog_3 < analog_2 ? 8'd0 : analog_3 - analog_2;
				endcase
			end
			2'b01: begin
				case (e_dbus[1:0])
					2'b00: adc_data <= analog_0;
					2'b01: adc_data <= analog_1;
					2'b10: adc_data <= analog_2;
					2'b11: adc_data <= analog_3;
				endcase
			end
			2'b11: begin
				case (e_dbus[1:0])
					2'b00: adc_data <= analog_0 < analog_3 ? 8'd0 : analog_0 - analog_3;
					2'b01: adc_data <= analog_1 < analog_3 ? 8'd0 : analog_1 - analog_3;
					2'b10: adc_data <= analog_2 < analog_3 ? 8'd0 : analog_2 - analog_3;
					2'b11: adc_data <= adc_data;
				endcase
			end
		endcase
	end

	if (~xresetl) begin
		adc_data <= 8'd0; // Power on to undefined state
	end
end

// Tristates between TOM/JERRY/68000

assign rw =
	(xrw_oe)         ? xrw_out   : //1'b1) &
	(j_xrw_oe)       ? j_xrw_out : //1'b1) &
	                   fx68k_rw;
//	(fx68k_bus_en)   ? fx68k_rw  : 1'b1;

assign xrw_in = rw;
assign j_xrw_in = rw;

// Note xsiz_oe[1:0] is 2 copies of aen; could just use aen or any bit of xsiz_oe
// Note j_xsiz_oe[1:0] is 2 copies of j_aen; could just use j_aen or any bit of j_xsiz_oe
assign siz =
	(xsiz_oe[0])      ? xsiz_out    : //2'b11) &
	(j_xsiz_oe[0])    ? j_xsiz_out  : //2'b11) &
	                    {fx68k_uds_n, fx68k_lds_n};
//	(fx68k_bus_en)    ? {fx68k_uds_n, fx68k_lds_n} : 2'b11;

assign xsiz_in = siz;
assign j_xsiz_in = siz;

// Note xdreql_oe is aen; could just use aen
assign dreql =
	(xdreql_oe)        ? xdreql_out   :
	(j_xdreql_oe)      ? j_xdreql_out :
	(fx68k_address_en) ? fx68k_as_n   :
	1'b1;

assign xdreql_in = dreql;
assign j_xdreql_in = dreql;

// Busses between TOM/JERRY/68000

// Address bus
// Note xa_oe[23:0] is 24 copies of aen; could just use aen or any bit of xa_oe
// Note j_xa_oe[23:0] is 24 copies of j_aen; could just use j_aen or any bit of j_xa_oe
assign abus[23:0] =
	(xa_oe[0])         ? xa_out[23:0]           : // Tom.
	(j_xa_oe[0])       ? j_xa_out[23:0]         : // Jerry.
	(fx68k_address_en) ? fx68k_byte_addr[23:0]  : // 68000.
	24'hFFFFFF; // FIXME: It's unknown if this is pulled up weakly by anything.

assign xa_in[23:0] = abus[23:0];

// Avoid inputting jerry's own output for timing reasons
// Note xa_oe[23:0] is 24 copies of aen; could just use aen or any bit of xa_oe
assign j_xa_in[23:0] =
	(xa_oe[0])         ? xa_out[23:0]          : // Tom.
	(fx68k_address_en) ? fx68k_byte_addr[23:0] : // 68000.
	24'hFFFFFF;

// Data Bus

reg [63:0] open_bus; // Chances are this should be capacitance based

always @(posedge sys_clk) begin
	if (~xresetl) begin
		open_bus <= 64'hFFFF_FFFF_FFFF_FFFF;
	end else begin
		open_bus <= dbus;
	end
end

//wire fx68k_dout_en = fx68k_bus_en & ~fx68k_rw; // The xba_in signal is because I don't trust accurate timing of the fx68k signals so we use tom to de-slop it.

// External Data Bus
wire e_dbus_oe = ~xexpl & rw;
wire e_dbus_we = ~xexpl & ~rw;

wire        gamedrive_cs = ~j_xgpiol_in[2] & ~xexpl;
wire        gamedrive_rd = e_dbus_oe;
wire        gamedrive_wr = e_dbus_we;
wire        gamedrive_oe;
wire [15:0] gamedrive_rdata;
wire [23:0] gamedrive_rom_pages;


gamedrive #(.CLK_HZ(SYS_CLK_HZ)) gamedrive_inst
(
	.clk          (sys_clk),
	.rst_n        (xresetl),
	.enable       (gamedrive_enable),
	.cs           (gamedrive_cs),
	.rd           (gamedrive_rd),
	.wr           (gamedrive_wr),
	.be           (~xwel[1:0]),
	.addr         (abus_out[23:0]),
	.wdata        (dbus[15:0]),
	.rdata        (gamedrive_rdata),
	.oe           (gamedrive_oe),

	.sd_lba       (gamedrive_sd_lba),
	.sd_rd        (gamedrive_sd_rd),
	.sd_wr        (gamedrive_sd_wr),
	.sd_ack       (gamedrive_sd_ack),
	.sd_buff_addr (gamedrive_sd_buff_addr),
	.sd_buff_dout (gamedrive_sd_buff_dout),
	.sd_buff_din  (gamedrive_sd_buff_din),
	.sd_buff_wr   (gamedrive_sd_buff_wr),
	.img_mounted  (gamedrive_img_mounted),
	.img_readonly (gamedrive_img_readonly),
	.img_size     (gamedrive_img_size),

	.uart_txd     (gamedrive_uart_txd),
	.uart_rxd     (gamedrive_uart_rxd),

	.led          (gamedrive_led),
	.reset_req    (gamedrive_reset_req),

	.rom_pages    (gamedrive_rom_pages),
	.rom_we       (gamedrive_rom_we),
	.rom_flat     (gamedrive_rom_flat),
	.irq          (gamedrive_irq),

	.serial_seed  (gamedrive_serial_seed),
	.serial_valid (gamedrive_serial_valid)
);

// The GameDrive owns the cart page map; identity while it is disabled.
assign addr_ch3 = gamedrive_rom_pages;

// The external data bus (ED) is driven when RW is high and XEXPL is low.
wire [7:0] e_dbus_7_0 =
	(os_rom_oe)         ? os_rom_q[7:0]     : // BIOS.
	(gamedrive_oe)      ? gamedrive_rdata[7:0] : // GameDrive emu.
	(cart_oe[0])        ? cart_qt[7:0]      : // Cart ROM.
	(joy_bus_oe)        ? joy_bus[7:0]      : // Joyports.
	(adc_oe)            ? adc_data[7:0]     : // Joystick DAC.. no idea what the out value of this should really be.
	8'hFF;                                    // External bus is pulled up.

wire [7:0] e_dbus_15_8 =
	(gamedrive_oe)      ? gamedrive_rdata[15:8] : // GameDrive emu.
	(cart_oe[0])        ? cart_qt[15:8]     : // Cart ROM.
	(joy_bus_oe)        ? joy_bus[15:8]     : // Joyports.
	8'hFF;                                    // External bus is pulled up.

wire [15:0] e_dbus_15_0 = {e_dbus_15_8, e_dbus_7_0};

wire [15:0] e_dbus_31_16 =
	(gamedrive_oe)   ? 16'hFFFF          : // GameDrive emu is 16-bit.
	(cart_oe[1])        ? cart_qt[31:16]    : // Cart ROM.
	16'hFFFF;                                 // External bus is pulled up.

wire [31:0] e_dbus = (e_dbus_we) ? dbus[31:0] : {e_dbus_31_16, e_dbus_15_8, e_dbus_7_0}; // Internal data bus writing.

// Primary Data Bus
wire [7:0] dbus_7_0 =
	(fx68k_data_en)      ? fx68k_dout[7:0]  : // 68000.
	open_bus[7:0];                            // Open bus.

wire [7:0] dbus_15_8 =
	(fx68k_data_en)      ? fx68k_dout[15:8] : // 68000.
	open_bus[15:8];                           // Open bus.

wire [15:0] dbus_15_0_no_j =
	(den[0])            ? xd_out[15:0]      : // Tom.
	(dram_oe[0])        ? dram_q[15:0]      : // DRAM.
	(e_dbus_oe)         ? e_dbus_15_0       : // External Bus.
	{dbus_15_8, dbus_7_0};                    // 68000, Open bus.

wire [15:0] dbus_15_0 =
	(j_den)             ? j_xd_out[15:0]    : // Jerry.
	(dbus_15_0_no_j);                         // Everything else.

wire [15:0] dbus_31_16 =
	(den[1])            ? xd_out[31:16]     : // Tom.
	(dram_oe[1])        ? dram_q[31:16]     : // DRAM.
	(e_dbus_oe)         ? e_dbus_31_16      : // Cart ROM (External Bus).
	open_bus[31:16];                          // Open bus.

wire [15:0] dbus_47_32 =
	(den[2])            ? xd_out[47:32]     : // Tom.
	(dram_oe[2])        ? dram_q[47:32]     : // DRAM.
	open_bus[47:32];                          // Open bus.

wire [15:0] dbus_63_48 =
	(den[2])            ? xd_out[63:48]     : // Tom.
	(dram_oe[2])        ? dram_q[63:48]     : // DRAM.
	open_bus[63:48];                          // Open bus.

assign dbus = {dbus_63_48, dbus_47_32, dbus_31_16, dbus_15_0};

assign xd_in[63:0] = dbus[63:0];
assign j_xd_in[15:0] = dbus_15_0_no_j;         // If we let jerry mux it's own lines it creates tons of logic loops
assign j_xd_in[31:16] = (j_den) ? j_xd_out[31:16] : 16'b11111111_11111111;	// Data bus bits [31:16] on Jerry are pulled High on the Jag schematic.

// DRAM

assign dram_a[9:0] = xma_in[9:0];
assign dram_d[63:0] = dbus[63:0];
assign dram_ras_n = xrasl[0];
assign dram_cas_n = xcasl[0];
assign dram_uw_n[3:0] = {xwel[7], xwel[5], xwel[3], xwel[1]};
assign dram_lw_n[3:0] = {xwel[6], xwel[4], xwel[2], xwel[0]};
assign dram_oe_n[3:0] = {xoel[2], xoel[2], xoel[1], xoel[0]}; // Note: OEL bit 2 is hooked up twice. This is true for the Jag schematic as well.

// TOM-specific tristates

// 8 FC[0..2] should be ignored when Jerry owns the bus
// Level 0 hardware
// Description These signals have to be tied off with resistors, as otherwise Tom can assume Jerry bus
// master cycles are the wrong type.

// Resistors are tied to 2 1 0 = vcc gnd vcc = 3'b101
assign xfc_in[0] = ((xfc_oe[0] ? xfc_out[0] : 1'd1) & (~fx68k_fc_en ? 1'd1 : fx68k_fc[0]));
assign xfc_in[1] = ((xfc_oe[1] ? xfc_out[1] : 1'd1) & (~fx68k_fc_en ? 1'd0 : fx68k_fc[1]));
assign xfc_in[2] = ((xfc_oe[2] ? xfc_out[2] : 1'd1) & (~fx68k_fc_en ? 1'd1 : fx68k_fc[2]));

// Wire-ORed with pullup (?)
assign xba_in = xba_oe ? xba_out : 1'b1;    // Bus Acknowledge.

// Wire-ORed with pullup (?)
assign xbrl_in = xbrl_oe ? xbrl_out : 1'b1; // Bus Request.
assign xhs_in = xhs_oe ? xhs_out : 1'b0;    // These are pulled down if not driven
assign xvs_in = xvs_oe ? xvs_out : 1'b0;

// Latching of memory configuration register on startup
// This XMA pins are pulled High or Low by resistors on the Jag board.
assign xma_in[0]  = (xma_oe[0])  ? xma_out[0]  : 1'b1; // ROMHI
assign xma_in[1]  = (xma_oe[1])  ? xma_out[1]  : 1'b0; // ROMWID0
assign xma_in[2]  = (xma_oe[2])  ? xma_out[2]  : 1'b0; // ROMWID1
assign xma_in[3]  = (xma_oe[3])  ? xma_out[3]  : 1'b0; // ?
assign xma_in[4]  = (xma_oe[4])  ? xma_out[4]  : 1'b0; // NOCPU (?)
assign xma_in[5]  = (xma_oe[5])  ? xma_out[5]  : 1'b0; // CPU32
assign xma_in[6]  = (xma_oe[6])  ? xma_out[6]  : 1'b1; // BIGEND
assign xma_in[7]  = (xma_oe[7])  ? xma_out[7]  : 1'b0; // EXTCLK
assign xma_in[8]  = (xma_oe[8])  ? xma_out[8]  : 1'b1; // 68K (?)
assign xma_in[9]  = (xma_oe[9])  ? xma_out[9]  : 1'b0;
assign xma_in[10] = (xma_oe[10]) ? xma_out[10] : 1'b0;

// JERRY-specific tristates

assign j_xjoy_in[0] = (j_xjoy_oe[0]) ? j_xjoy_out[0] : 1'b1; // DSP16.
assign j_xjoy_in[1] = (j_xjoy_oe[1]) ? j_xjoy_out[1] : 1'b1; // BIGEND.
assign j_xjoy_in[2] = (j_xjoy_oe[2]) ? j_xjoy_out[2] : 1'b0; // PCLK/2.
assign j_xjoy_in[3] = (j_xjoy_oe[3]) ? j_xjoy_out[3] : 1'b0; // EXTCLK.

assign j_xgpiol_in[0] = (j_xgpiol_oe[0]) ? j_xgpiol_out[0] : 1'b1;
assign j_xgpiol_in[1] = (j_xgpiol_oe[1]) ? j_xgpiol_out[1] : 1'b1;
assign j_xgpiol_in[2] = (j_xgpiol_oe[2]) ? j_xgpiol_out[2] : 1'b1;
assign j_xgpiol_in[3] = (j_xgpiol_oe[3]) ? j_xgpiol_out[3] : 1'b1;

assign j_xsck_in = j_xsck_oe ? j_xsck_out : b_xsck_oe ? b_xsck_out : 1'b1;
assign j_xws_in = j_xws_oe ? j_xws_out : b_xws_oe ? b_xws_out : 1'b1;
assign j_xvclk_in = j_xvclk_oe ? j_xvclk_out : j_xchrdiv;

wire [1:0] mouseX;
wire [1:0] mouseY;
wire mouseButton_l;
wire mouseButton_r;
wire mouseButton_m;

ps2_mouse mouse
(
	.reset(~xresetl),

	.clk(sys_clk),
	.ce(ce_26_6_p3),

	.ps2_mouse(ps2_mouse),      // 25-bit bus, from hps_io.

	.xout(mouseX),
	.yout(mouseY),
	.button_l(mouseButton_l),   // Active-LOW output!
	.button_r(mouseButton_r),   // Active-LOW output!
	.button_m(mouseButton_m)    // Active-LOW output!
);

// --- Raster beam counters ---
reg [11:0] beam_x = 12'd0;
reg [9:0] beam_y = 10'd0;

wire hsync_int = ~vga_hs; // active-high HSYNC
wire vsync_int = ~vga_vs; // active-high VSYNC
reg  prev_hs = 1'b0, prev_vs = 1'b0;

always @(posedge sys_clk) begin
	if (!xresetl) begin
		beam_x  <= 12'd0;
		beam_y  <= 10'd0;
		prev_hs <= 1'b0;
		prev_vs <= 1'b0;
	end else if (xvclk) begin
		prev_hs <= hsync_int;
		prev_vs <= vsync_int;

		// new frame
		if (~prev_vs && vsync_int) begin
		beam_x <= 12'd0;
		beam_y <= 10'd0;
		end
		// new line
		else if (~prev_hs && hsync_int) begin
		beam_x <= 12'd0;
		beam_y <= beam_y + 10'd1;
		end
		// advance within line
		else begin
		beam_x <= beam_x + 12'd1;
		end
	end
end

// Lightgun instance
wire lp0, lp1;
wire draw_crosshair;

wire use_mouse   = (lightgun_mode == 2'd3);
wire use_joy1    = (lightgun_mode == 2'd1);
wire use_joy2    = (lightgun_mode == 2'd2);
wire lg_enabled  = (lightgun_mode != 2'd0);
wire lg_port_select = 1'b0; // Move to option?

jaguar_lightgun lightgun_inst (
	.clk(sys_clk),
	.ce(xvclk),
	.reset(~xresetl),
	.ntsc(ntsc),
	.ps2_mouse(use_mouse ? ps2_mouse : 25'd0),
	.joy_x(use_joy1 ? analog_0 : analog_2),
	.joy_y(use_joy1 ? analog_1 : analog_3),
	.use_joystick(use_joy1 || use_joy2),
	.enable(lg_enabled),
	.port_select(lg_port_select),
	.crosshair_mode(lightgun_crosshair),
	.cycle(beam_x),
	.scanline(beam_y),
	.vsync(vsync_int),
	.blank(blank),
	.lp0(lp0),
	.lp1(lp1),
	.draw_crosshair(draw_crosshair)
);

// Keyboard for Port 1
wire       keyboard_port1_active;
wire [5:0] keyboard_port1_row_n;

jag_keyboard keyboard_port1_inst
(
	.clk     (sys_clk),
	.reset   (~xresetl),
	.enable  (keyboard_port1),

	.ps2_key (ps2_key),

	.col_n   (~j_xjoy_in[3] ? u374_reg[3:0] : 4'b1111),
	.active  (keyboard_port1_active),
	.row_n   (keyboard_port1_row_n)
);

// Team Tap for Port 1
wire [5:0] team_tap_port1_row_n;

jag_team_tap team_tap_port1_inst (
	.col_n(~j_xjoy_in[3] ? u374_reg[3:0] : 4'b1111),
	.enable(team_tap_port1),
	.row_n(team_tap_port1_row_n),

	// Controller A inputs
	.but_a_right(joystick_0[0]),
	.but_a_left(joystick_0[1]),
	.but_a_down(joystick_0[2]),
	.but_a_up(joystick_0[3]),
	.but_a_a(joystick_0[4]),
	.but_a_b(joystick_0[5]),
	.but_a_c(joystick_0[6]),
	.but_a_option(joystick_0[7]),
	.but_a_pause(joystick_0[8]),
	.but_a_1(joystick_0[9]),
	.but_a_2(joystick_0[10]),
	.but_a_3(joystick_0[11]),
	.but_a_4(joystick_0[12]),
	.but_a_5(joystick_0[13]),
	.but_a_6(joystick_0[14]),
	.but_a_7(joystick_0[15]),
	.but_a_8(joystick_0[16]),
	.but_a_9(joystick_0[17]),
	.but_a_0(joystick_0[18]),
	.but_a_star(joystick_0[19]),
	.but_a_hash(joystick_0[20]),

	// Controller B inputs
	.but_b_right(joystick_1[0]),
	.but_b_left(joystick_1[1]),
	.but_b_down(joystick_1[2]),
	.but_b_up(joystick_1[3]),
	.but_b_a(joystick_1[4]),
	.but_b_b(joystick_1[5]),
	.but_b_c(joystick_1[6]),
	.but_b_option(joystick_1[7]),
	.but_b_pause(joystick_1[8]),
	.but_b_1(joystick_1[9]),
	.but_b_2(joystick_1[10]),
	.but_b_3(joystick_1[11]),
	.but_b_4(joystick_1[12]),
	.but_b_5(joystick_1[13]),
	.but_b_6(joystick_1[14]),
	.but_b_7(joystick_1[15]),
	.but_b_8(joystick_1[16]),
	.but_b_9(joystick_1[17]),
	.but_b_0(joystick_1[18]),
	.but_b_star(joystick_1[19]),
	.but_b_hash(joystick_1[20]),

	// Controller C inputs
	.but_c_right(joystick_2[0]),
	.but_c_left(joystick_2[1]),
	.but_c_down(joystick_2[2]),
	.but_c_up(joystick_2[3]),
	.but_c_a(joystick_2[4]),
	.but_c_b(joystick_2[5]),
	.but_c_c(joystick_2[6]),
	.but_c_option(joystick_2[7]),
	.but_c_pause(joystick_2[8]),
	.but_c_1(joystick_2[9]),
	.but_c_2(joystick_2[10]),
	.but_c_3(joystick_2[11]),
	.but_c_4(joystick_2[12]),
	.but_c_5(joystick_2[13]),
	.but_c_6(joystick_2[14]),
	.but_c_7(joystick_2[15]),
	.but_c_8(joystick_2[16]),
	.but_c_9(joystick_2[17]),
	.but_c_0(joystick_2[18]),
	.but_c_star(joystick_2[19]),
	.but_c_hash(joystick_2[20]),

	// Controller D inputs
	.but_d_right(joystick_3[0]),
	.but_d_left(joystick_3[1]),
	.but_d_down(joystick_3[2]),
	.but_d_up(joystick_3[3]),
	.but_d_a(joystick_3[4]),
	.but_d_b(joystick_3[5]),
	.but_d_c(joystick_3[6]),
	.but_d_option(joystick_3[7]),
	.but_d_pause(joystick_3[8]),
	.but_d_1(joystick_3[9]),
	.but_d_2(joystick_3[10]),
	.but_d_3(joystick_3[11]),
	.but_d_4(joystick_3[12]),
	.but_d_5(joystick_3[13]),
	.but_d_6(joystick_3[14]),
	.but_d_7(joystick_3[15]),
	.but_d_8(joystick_3[16]),
	.but_d_9(joystick_3[17]),
	.but_d_0(joystick_3[18]),
	.but_d_star(joystick_3[19]),
	.but_d_hash(joystick_3[20])
);

// Team Tap for Port 2
wire [5:0] team_tap_port2_row_n;
wire [3:0] joy2_col_reversed = {u374_reg[4], u374_reg[5], u374_reg[6], u374_reg[7]};

jag_team_tap team_tap_port2_inst (
	.col_n(~j_xjoy_in[3] ? joy2_col_reversed : 4'b1111),
	.enable(team_tap_port2),
	.row_n(team_tap_port2_row_n),

	// Controller A inputs
	.but_a_right(joystick_1[0]),
	.but_a_left(joystick_1[1]),
	.but_a_down(joystick_1[2]),
	.but_a_up(joystick_1[3]),
	.but_a_a(joystick_1[4]),
	.but_a_b(joystick_1[5]),
	.but_a_c(joystick_1[6]),
	.but_a_option(joystick_1[7]),
	.but_a_pause(joystick_1[8]),
	.but_a_1(joystick_1[9]),
	.but_a_2(joystick_1[10]),
	.but_a_3(joystick_1[11]),
	.but_a_4(joystick_1[12]),
	.but_a_5(joystick_1[13]),
	.but_a_6(joystick_1[14]),
	.but_a_7(joystick_1[15]),
	.but_a_8(joystick_1[16]),
	.but_a_9(joystick_1[17]),
	.but_a_0(joystick_1[18]),
	.but_a_star(joystick_1[19]),
	.but_a_hash(joystick_1[20]),

	// Controller B inputs
	.but_b_right(joystick_2[0]),
	.but_b_left(joystick_2[1]),
	.but_b_down(joystick_2[2]),
	.but_b_up(joystick_2[3]),
	.but_b_a(joystick_2[4]),
	.but_b_b(joystick_2[5]),
	.but_b_c(joystick_2[6]),
	.but_b_option(joystick_2[7]),
	.but_b_pause(joystick_2[8]),
	.but_b_1(joystick_2[9]),
	.but_b_2(joystick_2[10]),
	.but_b_3(joystick_2[11]),
	.but_b_4(joystick_2[12]),
	.but_b_5(joystick_2[13]),
	.but_b_6(joystick_2[14]),
	.but_b_7(joystick_2[15]),
	.but_b_8(joystick_2[16]),
	.but_b_9(joystick_2[17]),
	.but_b_0(joystick_2[18]),
	.but_b_star(joystick_2[19]),
	.but_b_hash(joystick_2[20]),

	// Controller C inputs
	.but_c_right(joystick_3[0]),
	.but_c_left(joystick_3[1]),
	.but_c_down(joystick_3[2]),
	.but_c_up(joystick_3[3]),
	.but_c_a(joystick_3[4]),
	.but_c_b(joystick_3[5]),
	.but_c_c(joystick_3[6]),
	.but_c_option(joystick_3[7]),
	.but_c_pause(joystick_3[8]),
	.but_c_1(joystick_3[9]),
	.but_c_2(joystick_3[10]),
	.but_c_3(joystick_3[11]),
	.but_c_4(joystick_3[12]),
	.but_c_5(joystick_3[13]),
	.but_c_6(joystick_3[14]),
	.but_c_7(joystick_3[15]),
	.but_c_8(joystick_3[16]),
	.but_c_9(joystick_3[17]),
	.but_c_0(joystick_3[18]),
	.but_c_star(joystick_3[19]),
	.but_c_hash(joystick_3[20]),

	// Controller D inputs
	.but_d_right(joystick_4[0]),
	.but_d_left(joystick_4[1]),
	.but_d_down(joystick_4[2]),
	.but_d_up(joystick_4[3]),
	.but_d_a(joystick_4[4]),
	.but_d_b(joystick_4[5]),
	.but_d_c(joystick_4[6]),
	.but_d_option(joystick_4[7]),
	.but_d_pause(joystick_4[8]),
	.but_d_1(joystick_4[9]),
	.but_d_2(joystick_4[10]),
	.but_d_3(joystick_4[11]),
	.but_d_4(joystick_4[12]),
	.but_d_5(joystick_4[13]),
	.but_d_6(joystick_4[14]),
	.but_d_7(joystick_4[15]),
	.but_d_8(joystick_4[16]),
	.but_d_9(joystick_4[17]),
	.but_d_0(joystick_4[18]),
	.but_d_star(joystick_4[19]),
	.but_d_hash(joystick_4[20])
);

// Keyboard for Port 2
wire       keyboard_port2_active;
wire [5:0] keyboard_port2_row_n;

jag_keyboard keyboard_port2_inst
(
	.clk     (sys_clk),
	.reset   (~xresetl),
	.enable  (keyboard_port2),

	.ps2_key (ps2_key),

	.col_n   (~j_xjoy_in[3] ? joy2_col_reversed : 4'b1111),
	.active  (keyboard_port2_active),
	.row_n   (keyboard_port2_row_n)
);

// Standard controller mux instances (used when Team Tap is not active)
wire [5:0] joy2_row_n;
wire [5:0] joy1_row_n;


jag_controller_mux controller_mux_1
(
	.col_n      (~j_xjoy_in[3] ? u374_reg[3:0] : 4'b1111),
	.row_n      (joy1_row_n),

	.but_right  ((!mouse_ena_1) ? joystick_0[0] | (spinner_ena_1 & sp_out0[0]) : mouseY[0]),
	.but_left   ((!mouse_ena_1) ? joystick_0[1] | (spinner_ena_1 & sp_out0[1]) : mouseY[1]),
	.but_down   ((!mouse_ena_1) ? joystick_0[2] : mouseX[1]),
	.but_up     ((!mouse_ena_1) ? joystick_0[3] : mouseX[0]),
	.but_a      ((!mouse_ena_1) ? joystick_0[4] : joystick_0[4] | ~mouseButton_l),
	.but_b      ((!lg_enabled && (lg_port_select != 1'b0)) ? joystick_0[5] : joystick_0[5] | ~mouseButton_l),
	.but_c      (joystick_0[6]),
	.but_option (joystick_0[7]),
	.but_pause  ((!mouse_ena_1) ? joystick_0[8] : ~mouseButton_r),
	.but_1      (joystick_0[9]),
	.but_2      (joystick_0[10]),
	.but_3      (joystick_0[11]),
	.but_4      (joystick_0[12]),
	.but_5      (joystick_0[13]),
	.but_6      (joystick_0[14]),
	.but_7      (joystick_0[15]),
	.but_8      (joystick_0[16]),
	.but_9      (joystick_0[17]),
	.but_0      (joystick_0[18]),
	.but_star   (joystick_0[19]),
	.but_hash   (joystick_0[20])
);

jag_controller_mux controller_mux_2
(
	.col_n      (~j_xjoy_in[3] ? joy2_col_reversed : 4'b1111),
	.row_n      (joy2_row_n),
	.but_right  ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[0] : joystick_1[0]) | (spinner_ena_2 & sp_out1[0]) : mouseY[0]),
	.but_left   ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[1] : joystick_1[1]) | (spinner_ena_2 & sp_out1[1]) : mouseY[1]),
	.but_down   ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[2] : joystick_1[2]) : mouseX[1]),
	.but_up     ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[3] : joystick_1[3]) : mouseX[0]),
	.but_a      ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[4] : joystick_1[4]) : joystick_1[4] | ~mouseButton_l),
	.but_b      (team_tap_port1 ? joystick_4[5] : joystick_1[5]),
	.but_c      (team_tap_port1 ? joystick_4[6] : joystick_1[6]),
	.but_option (team_tap_port1 ? joystick_4[7] : joystick_1[7]),
	.but_pause  ((!mouse_ena_2) ? (team_tap_port1 ? joystick_4[8] : joystick_1[8]) : ~mouseButton_r),
	.but_1      (team_tap_port1 ? joystick_4[9] : joystick_1[9]),
	.but_2      (team_tap_port1 ? joystick_4[10] : joystick_1[10]),
	.but_3      (team_tap_port1 ? joystick_4[11] : joystick_1[11]),
	.but_4      (team_tap_port1 ? joystick_4[12] : joystick_1[12]),
	.but_5      (team_tap_port1 ? joystick_4[13] : joystick_1[13]),
	.but_6      (team_tap_port1 ? joystick_4[14] : joystick_1[14]),
	.but_7      (team_tap_port1 ? joystick_4[15] : joystick_1[15]),
	.but_8      (team_tap_port1 ? joystick_4[16] : joystick_1[16]),
	.but_9      (team_tap_port1 ? joystick_4[17] : joystick_1[17]),
	.but_0      (team_tap_port1 ? joystick_4[18] : joystick_1[18]),
	.but_star   (team_tap_port1 ? joystick_4[19] : joystick_1[19]),
	.but_hash   (team_tap_port1 ? joystick_4[20] : joystick_1[20])
);


reg [1:0] sp_out0;
reg [1:0] sp_out1;
wire [7:0] spthresh = spinner_speed[1] ? 8'h8<<spinner_speed : 8'h8>>spinner_speed;

always @(posedge sys_clk) begin
	reg [1:0] sp_prev;
	reg [11:0] accum_0;
	reg [11:0] accum_1;
	reg [8:0] spinner_0_abs;
	reg [8:0] spinner_1_abs;

	if (~xresetl) begin
		sp_out0 <= 2'b00;
		sp_out1 <= 2'b00;
		sp_prev <= 2'b00;
		accum_0 <= 12'd0;
		accum_1 <= 12'd0;
		spinner_0_abs <= 9'd0;
		spinner_1_abs <= 9'd0;
	end else begin
		if (spinner_0[7]) begin
			spinner_0_abs <= -$signed(spinner_0[7:0]);
		end else begin
			spinner_0_abs <= spinner_0[7:0];
		end

		if (spinner_1[7]) begin
			spinner_1_abs <= -$signed(spinner_1[7:0]);
		end else begin
			spinner_1_abs <= spinner_1[7:0];
		end

		sp_prev <= {spinner_1[8], spinner_0[8]};
		if (spinner_0[8] != sp_prev[0]) begin
			accum_0 <= accum_0 + spinner_0_abs;
		end

		if (spinner_1[8] != sp_prev[1]) begin
			accum_1 <= accum_1 + spinner_1_abs;
		end

		if (ce_26_6_p3) begin
			if (accum_0 >= spthresh) begin
				case({spinner_0[7], sp_out0})
					{1'b1, 2'b00}: sp_out0 <= 2'b01;
					{1'b1, 2'b01}: sp_out0 <= 2'b11;
					{1'b1, 2'b11}: sp_out0 <= 2'b10;
					{1'b1, 2'b10}: sp_out0 <= 2'b00;
					{1'b0, 2'b00}: sp_out0 <= 2'b10;
					{1'b0, 2'b10}: sp_out0 <= 2'b11;
					{1'b0, 2'b11}: sp_out0 <= 2'b01;
					{1'b0, 2'b01}: sp_out0 <= 2'b00;
				endcase
				accum_0 <= 0;
			end

			if (accum_1 >= spthresh) begin
				case({spinner_1[7], sp_out1})
					{1'b1, 2'b00}: sp_out1 <= 2'b01;
					{1'b1, 2'b01}: sp_out1 <= 2'b11;
					{1'b1, 2'b11}: sp_out1 <= 2'b10;
					{1'b1, 2'b10}: sp_out1 <= 2'b00;
					{1'b0, 2'b00}: sp_out1 <= 2'b10;
					{1'b0, 2'b10}: sp_out1 <= 2'b11;
					{1'b0, 2'b11}: sp_out1 <= 2'b01;
					{1'b0, 2'b01}: sp_out1 <= 2'b00;
				endcase
				accum_1 <= 0;
			end
		end
	end
end

// JOYSTICK INTERFACE
//
// There are two joystick connectors each of which is a 15-pin high
// density 'D' socket. The pinouts are as follows:
//
// PIN    J5        J6
// 1      JOY3      JOY4      /COL0 out
// 2      JOY2      JOY5      /COL1 out
// 3      JOY1      JOY6      /COL2 out
// 4      JOY0      JOY7      /COL3 out
// 5      PAD0X     PAD1X
// 6      BO/LP0    B2/LP1    /ROW0 in
// 7      +5V       +5V
// 8      NC        NC
// 9      GND       GND
// 10     B1        B3
// 11     JOY11     JOY15     /ROW1 in
// 12     JOY10     JOY14     /ROW2 in
// 13     JOY9      JOY13     /ROW3 in
// 14     JOY8      JOY12     /ROW4 in
// 15     PAD0Y     PAD1Y
//
assign joy[0] = cart_ee_do_oe ? cart_ee_do : 1'b1;
assign joy[7:1] = ~j_xjoy_in[3] ? u374_reg[7:1] : 7'b1111_111;      // Port 1, pins 4:2. / Port 2, pins 4:1.

// Select the appropriate row data based on Team Tap configuration
wire [5:0] selected_joy1_row = keyboard_port1_active ? keyboard_port1_row_n :
                               team_tap_port1        ? team_tap_port1_row_n :
                                                       joy1_row_n;
wire [5:0] selected_joy2_row = keyboard_port2_active ? keyboard_port2_row_n :
                               team_tap_port2        ? team_tap_port2_row_n :
                                                       joy2_row_n;

assign joy[8]  = selected_joy1_row[5];        // Port 1, pin 14. Mouse XB.
assign joy[9]  = selected_joy1_row[4];        // Port 1, pin 13. Mouse XA.
assign joy[10] = selected_joy1_row[3];        // Port 1, pin 12. Mouse YA / Rotary Encoder XA.
assign joy[11] = selected_joy1_row[2];        // Port 1, pin 11. Mouse YB / Rotary Encoder XB.
assign b[1]    = selected_joy1_row[1];        // Port 1, pin 10. B1. Mouse Left Button / Rotary Encoder button.
assign b[0]    = (lg_enabled && (lg_port_select == 1'b0)) ? lp0 : selected_joy1_row[0];        // Port 1, pin 6. BO/Light Pen 0. Mouse Right Button.

assign joy[12] = selected_joy2_row[5];        // Port 2, pin 14.
assign joy[13] = selected_joy2_row[4];        // Port 2, pin 13.
assign joy[14] = selected_joy2_row[3];        // Port 2, pin 12.
assign joy[15] = selected_joy2_row[2];        // Port 2, pin 11.
assign b[3]    = selected_joy2_row[1];        // Port 2, pin 10. B3.
assign b[2]    = (lg_enabled && (lg_port_select == 1'b1)) ? lp1 : selected_joy2_row[0];        // Port 2, pin 6. B2/Light Pen 1.

assign b[4] = ntsc;             // 0=PAL, 1=NTSC
assign b[5] = 1'b1;             // 256 (number of columns of the DRAM)
assign b[6] = 1'b1;             // Unused open
assign b[7] = 1'b0;             // Unused short

always @(posedge sys_clk) begin
	if (~xresetl) begin
		u374_clk_prev <= 1'b1;
		u374_reg[7:0] <= 8'b11111111;
	end else begin
		u374_clk_prev <= j_xjoy_in[2];
		if (~u374_clk_prev & j_xjoy_in[2]) begin
			u374_reg[7:0] <= e_dbus[7:0];
		end
	end
end

assign joy_bus[7:0] =
	((~j_xjoy_in[0]) ? joy[7:0] : 8'hFF) &  // enables joystick on the ebus, which can be either the latch if xjoy_in[3] is low, or the joystick inputs.
	((~j_xjoy_in[1]) ? b[7:0] : 8'hFF);     // Enables system jumper "b bus" output onto the external bus.

assign joy_bus[15:8] = (~j_xjoy_in[0]) ? joy[15:8] : 8'b11111111; // Output enables the 16 joystick input pins onto the ebus. (upper byte).
assign joy_bus_oe = (~j_xjoy_in[0] | ~j_xjoy_in[1]);

// EEPROM INTERFACE
assign cart_ee_cs = j_xgpiol_in[1];
assign cart_ee_sk = j_xgpiol_in[0];
wire cart_ee_gpio0 = ~xexpl & ~j_xgpiol_in[0];
reg cart_ee_di_latched = 1'b0;
assign cart_ee_di = cart_ee_di_latched;
// The CD-side 93C46 DO pin is pulled down on the board when the device is deselected.
assign b_ee_dout = cd_ee_do_oe ? cd_ee_do : 1'b0;
assign cd_ee_cs = b_ee_cs;
assign cd_ee_sk = b_ee_sk;
assign cd_ee_di = b_ee_din;

// DI is bit 0 of the external bus. On a GPIO_0 read nothing drives it and the pull-up makes it 1.
always @(posedge sys_clk) begin
	if (!xresetl) begin
		cart_ee_di_latched <= 1'b0;
	end else if (cart_ee_gpio0) begin
		cart_ee_di_latched <= e_dbus[0];
	end
end

assign cart_bram_addr = cart_ee_bram_addr;
assign cart_bram_data = cart_ee_bram_data;
assign cart_bram_wr = cart_ee_bram_wr;
assign cd_bram_addr = cd_ee_bram_addr;
assign cd_bram_data = cd_ee_bram_data;
assign cd_bram_wr = cd_ee_bram_wr;

eeprom_93c46_x16 cart_eeprom_inst
(
	.sys_clk (sys_clk),
	.resetl  (xresetl),
	.autosize(auto_eeprom),
	.hintw   (xwel[0]),
	.cs      (cart_ee_cs && cart_ee_en),
	.sk      (cart_ee_sk),
	.din     (cart_ee_di),
	.dout    (cart_ee_do),
	.dout_oe (cart_ee_do_oe),

	.bram_addr( cart_ee_bram_addr ),
	.bram_data( cart_ee_bram_data ),
	.bram_q   ( cart_bram_q ),
	.bram_wr  ( cart_ee_bram_wr )
);

eeprom_93c46_x16 cd_eeprom_inst
(
	.sys_clk (sys_clk),
	.resetl  (xresetl),
	.autosize(1'b0),
	.hintw   (1'b1),
	.cs      (cd_ee_cs || ~cd_en),
	.sk      (cd_ee_sk),
	.din     (cd_ee_di),
	.dout    (cd_ee_do),
	.dout_oe (cd_ee_do_oe),

	.bram_addr( cd_ee_bram_addr ),
	.bram_data( cd_ee_bram_data ),
	.bram_q   ( cd_bram_q ),
	.bram_wr  ( cd_ee_bram_wr )
);

assign abus_out[23:0] = {abus[23:3], xmaska[2:0]};

// OS ROM
assign os_rom_ce_n = xromcsl[0];
assign os_rom_oe_n = xoel[0];

// CART
assign cart_ce_n = xromcsl[1];
assign cart_oe_n[0] = xoel[0];
assign cart_oe_n[1] = xoel[1];

// TOM
wire tom_tlw;

wire hblank_sig, vblank_sig;

assign hblank = hblank_sig;
assign vblank = vblank_sig;

_tom tom_inst
(
	.xbgl            (xbgl),
	.xdbrl           (xdbrl[1:0]),
	.xlp             (xlp),
	.xdint           (xdint),
	.xtest           (xtest),
	.xpclk           (j_xpclkout),
	.xvclk           (xvclk),
	.xwaitl          (xwaitl),
	.xresetl         (j_xresetl),
	.xd_out          (xd_out[63:0]),
	.xd_oe           (xd_oe[63:0]),
	.xd_in           (xd_in[63:0]),
	.xa_out          (xa_out[23:0]),
	.xa_oe           (xa_oe[23:0]),
	.xa_in           (xa_in[23:0]),
	.xma_out         (xma_out[10:0]),
	.xma_oe          (xma_oe[10:0]),
	.xma_in          (xma_in[10:0]),
	.xhs_out         (xhs_out),
	.xhs_oe          (xhs_oe),
	.xhs_in          (xhs_in),
	.xvs_out         (xvs_out),
	.xvs_oe          (xvs_oe),
	.xvs_in          (xvs_in),
	.xsiz_out        (xsiz_out[1:0]),
	.xsiz_oe         (xsiz_oe[1:0]),
	.xsiz_in         (xsiz_in[1:0]),
	.xfc_out         (xfc_out[2:0]),
	.xfc_oe          (xfc_oe[2:0]),
	.xfc_in          (xfc_in[2:0]),
	.xrw_out         (xrw_out),
	.xrw_oe          (xrw_oe),
	.xrw_in          (xrw_in),
	.xdreql_out      (xdreql_out),
	.xdreql_oe       (xdreql_oe),
	.xdreql_in       (xdreql_in),
	.xba_out         (xba_out),
	.xba_oe          (xba_oe),
	.xba_in          (xba_in),
	.xbrl_out        (xbrl_out),
	.xbrl_oe         (xbrl_oe),
	.xbrl_in         (xbrl_in),
	.xr              (xr[7:0]),
	.xg              (xg[7:0]),
	.xb              (xb[7:0]),
	.xinc            (xinc),
	.xoel            (xoel[2:0]),
	.xmaska          (xmaska[2:0]),
	.xromcsl         (xromcsl[1:0]),
	.xcasl           (xcasl[1:0]),
	.xdbgl           (xdbgl),
	.xexpl           (xexpl),
	.xdspcsl         (xdspcsl),
	.xwel            (xwel[7:0]),
	.xrasl           (xrasl[1:0]),
	.xdtackl         (xdtackl),
	.xintl           (xintl),
	// below signals NOT_NETLIST
	.hs_o            (hs_o),
	.hhs_o           (hhs_o),
	.vs_o            (vs_o),
	.refreq          (refreq),
	.obbreq          (obbreq),
	.bbreq           (bbreq[1:0]),
	.gbreq           (gbreq[1:0]),
	.blank           (blank),
	.hblank          (hblank_sig),
	.vblank          (vblank_sig),
	.hsync           (vga_hs),
	.vsync           (vga_vs),
	.interlaced      (interlaced),
	.pix_ce_div      (pix_ce_div),
	.active_video    (active_video),
	.tlw             (tlw),
	.ram_rdy         (ram_rdy),
	.aen             (aen),
	.den             (den[2:0]),
	.sys_clk         (sys_clk),
	.startcas        (startcas),
	.d3a             (d3a),
	.d3b             (d3b),
	.we              (we[7:0]),
	.startwep        (startwep),
	.bmp_next        (bmp_next[7:0]),
	.late_en         (dram_late_en & dram_oe[2]),
	.late            (dram_late[31:0]),
	.startwe         (startwe),
	.atp             (dram_addrp[10:3]),
	.vintbugfix      (vintbugfix),
	.olpbugfix       (olpbugfix),
	.turbo           (turbo),
	.ntsc            (ntsc)
);

wire audio_clk;
wire jerry_tlw;

wire [15:0] dspwd;

_j_jerry jerry_inst
(
	.xdspcsl         (j_xdspcsl),
	.xpclkosc        (j_xpclkosc),
	.xpclkin         (j_xpclkin),
	.xdbgl           (j_xdbgl),
	.xoel_0          (j_xoel_0),
	.xwel_0          (j_xwel_0),
	.xserin          (j_xserin),
	.xdtackl         (j_xdtackl),
	.xi2srxd         (j_xi2srxd),
	.xeint           (j_xeint[1:0]),
	.xtest           (j_xtest),
	.xchrin          (j_xchrin),  // Should be 14.3mhz, ntsc clock. Not needed for fpga design.
	.xresetil        (xresetl),
	.xd_out          (j_xd_out[31:0]),
	.xd_oe           (j_xd_oe[31:0]),
	.xd_in           (j_xd_in[31:0]),
	.xa_out          (j_xa_out[23:0]),
	.xa_oe           (j_xa_oe[23:0]),
	.xa_in           (j_xa_in[23:0]),
	.xjoy_out        (j_xjoy_out[3:0]),
	.xjoy_oe         (j_xjoy_oe[3:0]),
	.xjoy_in         (j_xjoy_in[3:0]),
	.xgpiol_out      (j_xgpiol_out[5:0]), // 4 and 5 included
	.xgpiol_oe       (j_xgpiol_oe[3:0]),
	.xgpiol_in       (j_xgpiol_in[3:0]),
	.xsck_out        (j_xsck_out),
	.xsck_oe         (j_xsck_oe),
	.xsck_in         (j_xsck_in),
	.xws_out         (j_xws_out),
	.xws_oe          (j_xws_oe),
	.xws_in          (j_xws_in),
	.xvclk_out       (j_xvclk_out),
	.xvclk_oe        (j_xvclk_oe),
	.xvclk_in        (j_xvclk_in),
	.xsiz_out        (j_xsiz_out[1:0]),
	.xsiz_oe         (j_xsiz_oe[1:0]),
	.xsiz_in         (j_xsiz_in[1:0]),
	.xrw_out         (j_xrw_out),
	.xrw_oe          (j_xrw_oe),
	.xrw_in          (j_xrw_in),
	.xdreql_out      (j_xdreql_out),
	.xdreql_oe       (j_xdreql_oe),
	.xdreql_in       (j_xdreql_in),
	.xdbrl           (j_xdbrl[1:0]),
	.xint            (j_xint),
	.xserout         (j_xserout),
	.xvclkdiv        (j_xvclkdiv),
	.xchrdiv         (j_xchrdiv),
	.xpclkout        (j_xpclkout),
	.xpclkdiv        (j_xpclkdiv),
	.xresetl         (j_xresetl),
	.xchrout         (j_xchrout),
	.xrdac           (j_xrdac[1:0]),
	.xldac           (j_xldac[1:0]),
	.xiordl          (j_xiordl),
	.xiowrl          (j_xiowrl),
	.xi2stxd         (j_xi2stxd),
	.xcpuclk         (j_xcpuclk),
	.tlw             (tlw),
	.tlw_0           (tlw),
	.tlw_1           (tlw),
	.tlw_2           (tlw),
	.aen             (j_aen),
	.den             (j_den),
	.ainen           (j_ainen),
	.snd_l           (snd_l),
	.snd_r           (snd_r),
	.snd_clk         (audio_clk),
	.dspwd           (dspwd),
	.snd_eq          (aud_16_eq),
	.sys_clk         (sys_clk)
);

wire b_ewe0l = xwel[0];
wire b_ewe2l = xwel[2];
wire b_eoe0l = xoel[0];
wire b_eoe1l = xoel[1];
wire [31:0] b_dout;
wire b_doe;
wire b_i2srxd;
wire b_sen;
wire b_sck;
wire b_ws;
wire b_ee_cs;
wire b_ee_sk;
wire b_ee_dout;
wire b_ee_din;
// External I2S stands in for the CD player: it replaces Butch's SCK/WS/RXD into Jerry,
// so the Jaguar's own software decides what is heard. The USER pins are asynchronous
// and Jerry's I2S logic runs on sys_clk edges, so synchronize them first.
reg [1:0] ext_sck_s = 2'b00;
reg [1:0] ext_ws_s = 2'b00;
reg [1:0] ext_rxd_s = 2'b00;
always @(posedge sys_clk) begin
	ext_sck_s <= {ext_sck_s[0], i2s_wired_sck};
	ext_ws_s <= {ext_ws_s[0], i2s_wired_ws};
	ext_rxd_s <= {ext_rxd_s[0], i2s_wired_i2srxd};
end
wire b_xsck_oe = i2s_wired_override ? 1'b1 : b_sen;
wire b_xsck_out = i2s_wired_override ? ext_sck_s[1] : b_sck;
wire b_xws_oe = b_xsck_oe;
wire b_xws_out = i2s_wired_override ? ext_ws_s[1] : b_ws;
wire b_eint;
wire [31:0] cart_qt = b_doe ? b_dout : cart_q;

assign j_xi2srxd = i2s_wired_override ? ext_rxd_s[1] : cd_en ? b_i2srxd : 1'b1; // Pulled up on the board.

_butch butch_inst
(
	.resetl          (xresetl),
	.clk             (xvclk),
	.cart_ce_n       (cart_ce_n),
	.cd_en           (cd_en),
	.cd_ex           (cd_ex),
	.cd_latency_en   (cd_latency_en),
	.cd_swap         (cd_swap),
	.eoe0l           (b_eoe0l),
	.eoe1l           (b_eoe1l),
	.ewe0l           (b_ewe0l),
	.ewe2l           (b_ewe2l),
	.ain             (abus_out[23:0]),
	.din             (xd_in[31:0]), // e_dbus[31:0]?
	.dout            (b_dout[31:0]),
	.doe             (b_doe),
	.audbus_out      (audbus_out[29:0]),
	.aud_in          (aud_in[63:0]),
	.aud_cmp         (aud_in[63:0]),
	.audwaitl        (audwaitl),
	.aud_cbusy       (aud_busy),
	.cdg_in          (cdg_in[63:0]),
	.i2srxd          (b_i2srxd),
	.eint            (b_eint),
	.sen             (b_sen),
	.sck             (b_sck),
	.ws              (b_ws),
	.override        (b_override),
	.aud_ce          (aud_ce),
	.aud_sess        (aud_sess),
	.force_music_cd  (force_music_cd),
	.toc_addr        (toc_addr),
	.toc_data        (toc_data),
	.toc_wr          (toc_wr),
	.toc_done        (toc_done),
	.eeprom_cs       (b_ee_cs),
	.eeprom_sk       (b_ee_sk),
	.eeprom_dout     (b_ee_din),
	.eeprom_din      (b_ee_dout),
	.dohacks         (dohacks),
	.hackbus         (hackbus),
	.hackbus1        (hackbus1),
	.hackbus2        (hackbus2),
	.overflowo       (overflow),
	.underflowo      (underflow),
	.errflowo        (errflow),
	.unhandledo      (unhandled),
	.cd_valid        (cd_valid),
	.cd_sector2448   (cd_sector2448),
	.sys_clk         (sys_clk)
);
wire hackbus;
wire hackbus1;
wire hackbus2;
// Motorola 68000
wire fx68k_reset_pull, fx68k_halt_pull;
assign fx68k_halt      = ~fx68k_halt_pull & j_xresetl & xresetl; // Own resistor: the RESET instruction does not halt the CPU.
assign fx68k_rst       = ~fx68k_reset_pull & j_xresetl & xresetl;
assign fx68k_dtack_n   = xdtackl;               // Should be able to just use xdtackl directly now, as the Bus Request signals are hooked up to FX68K.
assign fx68k_vpa_n     = 1'b1;                  // The real Jag has VPA_N on the 68K tied High, which means it's NOT using auto-vector for the interrupt. ElectronAsh.
assign fx68k_berr_n    = 1'b1;                  // The real Jag has BERR_N on the 68K tied High.
assign fx68k_ipl_n     = {1'b1, xintl, 1'b1};   // The Jag only uses Interrupt level 2 on the 68000.
assign fx68k_din       = hackbus ? 16'h0 : hackbus1 ? 16'h4e71: hackbus2 ? (dbus[15:0] ^ 16'h0100):dbus[15:0];
assign fx68k_br_n      = xbrl_in;               // Bus Request.
assign fx68k_bgack_n   = xba_in;                // Bus Grant Acknowledge.
assign fx68k_byte_addr = {fx68k_address, 1'b0};

// 74AC74 flip-flop for the 68K's BG signal, presumably to address one of the documented hardware bugs
flipflop xbgl_ff
(
	.sys_clk (sys_clk),
	.clk     (~fx68k_bg_n),
	.set     (fx68k_bgack_n),
	.data    (1'b0),
	.clear   (1'b1),
	.q       (xbgl)
);

assign fx68k_clk = turbo ? (ce_26_6_p1 | ce_26_6_p2) : j_xcpuclk;
assign m68k_clk = fx68k_clk;

`define ACCURATE_CPU
`ifdef ACCURATE_CPU
m68kcpu m68k_inst
(
	.MCLK         (sys_clk),
	.CLK          (fx68k_clk),
	.VPA          (fx68k_vpa_n),
	.BR           (fx68k_br_n),
	.BGACK        (fx68k_bgack_n),
	.DTACK        (fx68k_dtack_n),
	.IPL          (fx68k_ipl_n),
	.BERR         (fx68k_berr_n),
	.RESET_i      (fx68k_rst),
	.RESET_pull   (fx68k_reset_pull),
	.HALT_i       (fx68k_halt),
	.HALT_pull    (fx68k_halt_pull),
	.DATA_i       (m68k_di),
	.DATA_o       (fx68k_dout),
	.DATA_z       (fx68k_data_z),
	.E_CLK        (fx68k_e),
	.BG           (fx68k_bg_n),
	.FC           (fx68k_fc),
	.FC_z         (fx68k_fc_z),
	.RW           (fx68k_rw),
	.RW_z         (fx68k_rw_z),
	.ADDRESS      (fx68k_address),
	.ADDRESS_z    (fx68k_address_z),
	.AS           (fx68k_as_n),
	.LDS          (fx68k_lds_n),
	.UDS          (fx68k_uds_n),
	.strobe_z     ()
);
`endif
assign m68k_addr = fx68k_address;
assign m68k_bus_do = fx68k_din;

// NTSC Virtual Jaguar:
// 68000: 6525   GPU Internal: 88554   GPU External: 89907
// H/W NTSC:
// 68000: 2101   GPU Internal: 10545   GPU External: 11057
// H/W PAL:
// 68000: 2679   GPU Internal: 12865   GPU External: 13452
// Mister NTSC:
// 68000: 2168   GPU Internal: 10819   GPU External: 1138

`ifndef ACCURATE_CPU
assign fx68k_reset_pull = 1'b1;
wire fx68k_phi1 = xvclk & (~j_xcpuclk || turbo);
wire fx68k_phi2 = tlw & (j_xcpuclk || turbo);

always @(posedge sys_clk) begin
//	old_j_xcpuclk <= j_xcpuclk;
end
fx68k fx68k_inst
(
	.clk            (sys_clk),         // input system clock
	.HALTn          (1'b1),
	.extReset       (~j_xresetl),      // input
	.pwrUp          (fx68k_rst),       // input
	.enPhi1         (fx68k_phi1),      // input
	.enPhi2         (fx68k_phi2),      // input
	.eRWn           (fx68k_rw),        // output
	.ASn            (fx68k_as_n),      // output
	.LDSn           (fx68k_lds_n),     // output
	.UDSn           (fx68k_uds_n),     // output
	.E              (fx68k_e),         // output
	.VMAn           (fx68k_vma_n),     // output
	.FC0            (fx68k_fc[0]),     // output
	.FC1            (fx68k_fc[1]),     // output
	.FC2            (fx68k_fc[2]),     // output
//  .oRESETn        (oRESETn),         // output
//  .oHALTEDn       (oHALTEDn),        // output
	.DTACKn         (fx68k_dtack_n),   // input
	.VPAn           (fx68k_vpa_n),     // input - Tied HIGH on the real Jag.
	.BERRn          (fx68k_berr_n),    // input - Tied HIGH on the real Jag.
	.BRn            (fx68k_br_n),      // input
	.BGn            (fx68k_bg_n),      // output
	.BGACKn         (fx68k_bgack_n),   // input
	.IPL0n          (fx68k_ipl_n[0]),  // input
	.IPL1n          (fx68k_ipl_n[1]),  // input
	.IPL2n          (fx68k_ipl_n[2]),  // input
	.iEdb           (m68k_di),       // input
	.oEdb           (fx68k_dout),      // output
	.eab            (fx68k_address)    // output
);
`endif

// VIDEO / 15 KHz (native) output...
assign vga_r = draw_crosshair ? 8'hFF : xr;
assign vga_g = draw_crosshair ? 8'h00 : xg;
assign vga_b = draw_crosshair ? 8'h00 : xb;
//assign vga_b = {xb[7:1], 1'b0}; // FIXME: Real Jaguar has the LSB of blue disconnected for no obvious reason.

// AUDIO / Philips TDA1545A model
wire   i2s_ws   = j_xws_in;
wire   i2s_data = j_xi2stxd;
wire   i2s_clk  = j_xsck_in;
wire   qws;
wire   mute;
wire [17:0] dac_iol;
wire [17:0] dac_ior;
wire        dac_sample_strobe;

// TDA1545A uses a EIAJ-like formatting and not standard I2S. Top men at atari appeared to work
// around this by adding a couple of flip flips onto jerry's output. That's why it's like that. The
// WS is inverted and frame timing is different. Any I2S fed to this has to keep this in mind. If it
// goes through jerry it should be fine.

flipflop mute_ff
(
	.sys_clk (sys_clk),
	.clk     (j_xjoy_in[2]),
	.set     (1'b1),
	.data    (e_dbus[8]),
	.clear   (xresetl),
	.q       (mute)
);

flipflop i2s_ws_ff
(
	.sys_clk (sys_clk),
	.clk     (i2s_clk),
	.set     (1'b1),
	.data    (i2s_ws),
	.clear   (mute),
	.q       (qws)
);

tda1545a tda1545a_inst
(
	.sys_clk       (sys_clk),
	.reset_n       (xresetl),
	.BCK           (i2s_clk),
	.WS            (qws),
	.DATA          (i2s_data),
	.GND           (1'b0),
	.IREF          (16'h8000),
	.IOL           (dac_iol),
	.IOR           (dac_ior),
	.pcm_l         (aud_16_l),
	.pcm_r         (aud_16_r),
	.sample_strobe (dac_sample_strobe)
);

endmodule

module flipflop
(
	input sys_clk,
	input clk,   // Rising edge only
	input clear, // Active low
	input set,   // Active low
	input data,

	output q,
	output q_n
);

reg data_latch = 0;
reg old_clk = 0;

wire clk_rising_edge = ~old_clk & clk;

always @(posedge sys_clk) begin
	old_clk <= clk;
	if (clk_rising_edge)
		data_latch <= data;
	if (~clear)
		data_latch <= 1'b0;
	if (~set)
		data_latch <= 1'b1;
end

assign q = set ? (clear ? (clk_rising_edge ? data : data_latch) : 1'b0) : 1'b1;
assign q_n = (~set & ~clear) ? 1'b1 : ~q;

endmodule
