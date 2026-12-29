// A latch on a for-loop integer: i is assigned only while en is high.
module latch_loop_int (
  input  wire       en,
  input  wire [3:0] d,
  output reg  [3:0] q
);
  integer i;
  always @* begin
    q = 4'b0000;
    if (en) begin
      for (i = 0; i < 4; i = i + 1)
        q[i] = d[3 - i];
    end
  end
endmodule
