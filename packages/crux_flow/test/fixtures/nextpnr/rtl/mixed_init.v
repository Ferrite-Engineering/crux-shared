// A one-hot state register that powers up 4'b0001 beside a counter that
// powers up 8'h05, assigned in one always block. An iCE40 flip-flop powers
// up zero, so synthesis stores each bit that starts at one inverted, with
// a LUT on its output: the declared net state mixes one LUT output with
// three flip-flop outputs.
module mixed_init (
  input  wire       clk,
  input  wire       go,
  output reg  [3:0] state,
  output wire       hit
);
  reg [7:0] cnt = 8'h05;
  initial state = 4'b0001;
  always @(posedge clk) begin
    if (go) state <= {state[2:0], state[3]};
    cnt <= cnt + {4'b0, state};
  end
  assign hit = &cnt;
endmodule
