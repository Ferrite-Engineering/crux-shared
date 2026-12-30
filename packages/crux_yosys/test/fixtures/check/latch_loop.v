// A combinational loop through a latch: n feeds the latch on q, q feeds n.
module latch_loop (
  input  wire a,
  input  wire en,
  output reg  q
);
  wire n;
  assign n = a ^ q;
  always @* begin
    if (en) q = n;
  end
endmodule
