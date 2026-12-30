// Worst path through LUTs on nets named after flip-flop outputs. acc powers
// up all ones, which an iCE40 flip-flop cannot (it powers up zero), so
// synthesis stores acc inverted, with a LUT on each side of each flip-flop.
// The adder's LUT inputs then mix flip-flop outputs with LUT outputs, and
// Yosys names each such input bus as one net: a flip-flop's output and a
// LUT's output share a net name.
module lut_named (
  input  wire clk,
  input  wire d,
  output wire q
);
  reg [7:0] src_a;
  reg [7:0] acc = 8'hff;
  always @(posedge clk) begin
    src_a <= {src_a[6:0], d};
    acc <= acc + src_a;
  end
  assign q = ^acc;
endmodule
