//`include "defs.v"

module _add16sat
(
	output [15:0] r,
	output co,
	input [15:0] a,
	input [15:0] b,
	input cin,
	input sat,
	input eightbit,
	input hicinh
);
wire eightbit_n;
wire [7:0] q0;
wire [15:0] q1;
wire [11:8] q2;
wire [15:12] q3;
wire [1:0] carry;
wire btop;
wire ctop;
wire ctopb;
wire satt;
wire saturate;
wire hisaturate;

// ADDARRAY.NET (125) - eightbit\ : iv
assign eightbit_n = ~eightbit;

// ADDARRAY.NET (148) - add0 : fa4cs
// ADDARRAY.NET (151) - add1 : fa4cs
// ADDARRAY.NET (154) - add2 : fa4cs
// ADDARRAY.NET (157) - add3 : fa4cs
// ADDARRAY.NET (160) - addcg : cg4
// ADDARRAY.NET (162) - cin\[2] : or2
// ADDARRAY.NET (163) - cin\[3] : or2
// The chip adds four bits at a time, and cg4 looks ahead to give each group the carry of all bits below it.
// Eight bit mode holds back only the carry into bits 11-8. The one into bits 15-12 still counts the low
// byte, e.g. 0FF0 + 0020 carries into bit 12, unless hicinh holds it back too.
// Expand addition by one bit with cin to avoid 3 argument add
// Use seperate adders for each case to avoid stacking adds
wire z0,z1;
assign {carry[0],q0[7:0],z0} = {1'b0,a[7:0],cin} + {b[7:0],cin};
assign {carry[1],q1[15:0],z1} = {1'b0,a[15:0],cin} + {b[15:0],cin};
assign q2[11:8] = a[11:8] + b[11:8];
assign q3[15:12] = a[15:12] + b[15:12];

// ADDARRAY.NET (166) - co : aor1
assign co = carry[1];

// ADDARRAY.NET (207) - btop : mx2
assign btop = (eightbit) ? b[7] : b[15];

// ADDARRAY.NET (208) - ctop : mx2p
assign ctop = (eightbit) ? carry[0] : co;

// ADDARRAY.NET (209) - ctopb : nivh
assign ctopb = ctop;

// ADDARRAY.NET (213) - satt : eo
assign satt = btop ^ ctop;

// ADDARRAY.NET (214) - saturate : an2p
assign saturate = sat & satt;

// ADDARRAY.NET (215) - saturateb : nivh

// ADDARRAY.NET (219) - hisaturate : an2m
assign hisaturate = eightbit_n & saturate;

// ADDARRAY.NET (223) - r[0-7] : mx2p
assign r[7:0] = (saturate) ? {8{ctopb}} : q0[7:0];

// ADDARRAY.NET (224) - r[8-15] : mx2p
assign r[15:12] = (hisaturate) ? {4{ctopb}} : hicinh ? q3[15:12] : q1[15:12];
assign r[11:8] = (hisaturate) ? {4{ctopb}} : eightbit ? q2[11:8] : q1[11:8];

endmodule

