// A combinational loop through two cells: n1 feeds n2 and n2 feeds n1.
module comb_loop (
  input  wire a,
  input  wire b,
  output wire y
);
  wire n1;
  wire n2;
  assign n1 = a & n2;
  assign n2 = b | n1;
  assign y = n2;
endmodule
