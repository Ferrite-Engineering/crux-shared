// Worst path that ends at an inferred block RAM. A 16-bit adder writes mem,
// which synthesis maps to one iCE40 SB_RAM40_4K. no_rw_check drops the
// read-during-write bypass Yosys would otherwise build, so the adder feeds
// the RAM's write data directly and the deepest path ends at the RAM.
module ram_end (
  input  wire clk,
  input  wire d,
  output wire q
);
  reg [15:0] src_a;
  reg [15:0] src_b;
  reg [7:0]  waddr;
  reg [7:0]  raddr;
  (* no_rw_check *)
  reg [15:0] mem [0:255];
  reg [15:0] rdata;
  always @(posedge clk) begin
    src_a <= {src_a[14:0], d};
    src_b <= {src_b[14:0], d ^ src_b[15]};
    waddr <= waddr + 8'd1;
    raddr <= raddr + 8'd3;
    mem[waddr] <= src_a + src_b;
    rdata <= mem[raddr];
  end
  assign q = ^rdata;
endmodule
