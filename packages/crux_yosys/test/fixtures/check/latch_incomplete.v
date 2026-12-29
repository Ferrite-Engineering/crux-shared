// A latch from an incomplete always @*: q keeps its value when en is low.
module latch_incomplete (
  input  wire       en,
  input  wire [3:0] d,
  output reg  [3:0] q
);
  always @* begin
    if (en)
      q = d;
  end
endmodule
