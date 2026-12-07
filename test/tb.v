`default_nettype none
`timescale 1ns / 10fs

/* This testbench just instantiates the module and makes some convenient wires
   that can be driven / tested by the cocotb test.py.
*/
module tb #(
  parameter DEMO_WAIT_CYCLES = 48_000_000 // Override this in the iverilog compilation step with: -Ptb.DEMO_WAIT_CYCLES=...
) ();

  // Dump the signals to a FST file. You can view it with gtkwave or surfer.
  initial begin
    $dumpfile("tb.fst");
    if ($test$plusargs("waves")) $dumpvars(0, tb);
    #1;
  end

  // Wire up the inputs and outputs:
  reg clk;
  reg rst_n;
  reg ena;
  reg [7:0] ui_in;
  wire [7:0] uio_in;
  wire [7:0] uo_out;
  wire [7:0] uio_out;
  wire [7:0] uio_oe;
  reg host_oe = 0;
  reg [1:0] host_lines = 2'b01;
  wire [1:0] usb_lines;
  assign usb_lines = host_oe ? host_lines : 2'bzz;
  assign usb_lines[0] = uio_oe[0] ? uio_out[0] : 1'bz;
  assign usb_lines[1] = uio_oe[1] ? uio_out[1] : 1'bz;
  assign (pull1, highz0) usb_lines[0] = uio_out[2];
  pulldown (weak0) (usb_lines[0]);
  pulldown (weak0) (usb_lines[1]);
  assign uio_in = {6'b0, usb_lines};

`ifdef GL_TEST
  wire VPWR = 1'b1;
  wire VGND = 1'b0;
`endif

  tt_um_algofoogle_urish_usb_cdc
`ifndef GL_TEST
    // DEMO_WAIT_CYCLES can optionally be overridden in RTL sims to make
    // the transmissions happen much faster:
    #(.DEMO_WAIT_CYCLES(DEMO_WAIT_CYCLES))
`endif
    user_project (
      // Include power ports for the Gate Level test:
`ifdef GL_TEST
      .VPWR(VPWR),
      .VGND(VGND),
`endif
      .ui_in  (ui_in),    // Dedicated inputs
      .uo_out (uo_out),   // Dedicated outputs
      .uio_in (uio_in),   // IOs: Input path
      .uio_out(uio_out),  // IOs: Output path
      .uio_oe (uio_oe),   // IOs: Enable path (active high: 0=input, 1=output)
      .ena    (ena),      // enable - goes high when design is selected
      .clk    (clk),      // clock
      .rst_n  (rst_n)     // not reset
  );

endmodule
