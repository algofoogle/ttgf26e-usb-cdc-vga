/*
 * tt_um_algofoogle_urish_usb_cdc.v
 * Primitive VGA demo with USB CDC interface, for Tiny Tapeout
 * Authors: Uri Shaked and Anton Maurovic
 */

`default_nettype none

localparam BIT_SAMPLES = 'd4;

module tt_um_algofoogle_urish_usb_cdc #(
  parameter DEMO_WAIT_CYCLES = 48_000_000 // This can be overridden for speeding up RTL sims.
) (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

  wire _unused = &{ui_in, 1'b0};
  wire usb_tx_en;
  assign uio_oe = {6'b100001, usb_tx_en, usb_tx_en};

  // Tie off unused outputs:
  assign uio_out[6:3] = 0;

  // Demo mode
  wire       demo_valid;    // Is our main module presenting valid data?
  wire [7:0] demo_data;     // The data is our main module presenting (when demo_valid).
  wire       usb_in_ready;  // Is our USB module ready to transmit?

  wire       demo_enable = 1'b1;
  wire [7:0] usb_in_data  = demo_data;
  wire       usb_in_valid = demo_valid;

  demo_mode #(
      .CLK_HZ       (48_000_000),
      .WAIT_CYCLES  (DEMO_WAIT_CYCLES)
  ) u_demo (
      .clk          (clk),
      .rst_n        (rst_n),
      .enable       (demo_enable),
      .ready_i      (usb_in_ready), // Tells our demo module when our USB module is ready for its data.
      .data_o       (demo_data),    // Data out from the demo module => into the USB module.
      .valid_o      (demo_valid)    // Goes high when demo_data is valid => into the USB module.
  );

  wire [1:0] rr;
  wire [1:0] gg;
  wire [1:0] bb;

  wire reset = ~rst_n;

  reg vga_clk;

  always @(posedge clk) begin
    vga_clk <= reset ? 1'b0 : ~vga_clk;
  end

  wire hsync_n, vsync_n;
  wire hsync, vsync;
  wire visible;
  assign {hsync_n,vsync_n} = ~{hsync,vsync};
  wire [9:0] hpos;
  wire [9:0] vpos;
  wire hmax, vmax;
  vga_sync vga_sync(
    .clk      (vga_clk),
    .reset    (reset),
    .hsync    (hsync),
    .vsync    (vsync),
    .hpos     (hpos),
    .vpos     (vpos),
    .hmax     (hmax),
    .vmax     (vmax),
    .visible  (visible)
  );

  wire usb_host_data_valid;
  wire [7:0] usb_host_data_out;

  reg [9:0] cursor_x;
  reg [9:0] cursor_y;
  reg [3:0] cursor_color;
  reg [1:0] incoming_count;
  reg [15:0] new_cursor_payload;

  always @(posedge clk) begin
    if (reset) begin
      cursor_x <= 0;
      cursor_y <= 0;
      cursor_color <= 0;
      new_cursor_payload <= 0;
      incoming_count <= 0;
    end else if (usb_host_data_valid && ready_for_usb_host_data) begin
      if (incoming_count == 2) begin
        // We're loading the 3rd (last) byte now, so apply it with the whole payload:
        {cursor_x, cursor_y, cursor_color} <= {new_cursor_payload, usb_host_data_out};
        incoming_count <= 0;
      end else begin
        // Loading the 1st or 2nd byte:
        new_cursor_payload <= {new_cursor_payload[7:0], usb_host_data_out};
        incoming_count <= incoming_count + 1;
      end
    end
  end

  wire [9:0] chpos = hpos - cursor_x;
  wire [9:0] cvpos = vpos - cursor_y;

  wire in_cursor = 
    (chpos >= 0) && (chpos < 32) &&
    (cvpos >= 0) && (cvpos < 32);

  wire ready_for_usb_host_data = 1'b1; // Can be used to apply backpressure if not 1.

  wire [5:0] cursor_ext_base = {
    cursor_color[2], 1'b0,
    cursor_color[1], 1'b0,
    cursor_color[0], 1'b0
  };

  assign {rr,gg,bb} =
    (!visible)            ? 6'b00_00_00 :
    in_cursor             ? (cursor_ext_base | (cursor_color[3] ? (cursor_ext_base >> 1) : 0)) :
    // in_cursor_square      ? 6'b00_00_00 :
    {(hpos[1:0] ^ vpos[1:0]), (hpos[3:2] ^ vpos[3:2]), (hpos[5:4] ^ vpos[5:4])};

  assign uo_out = {
    // Per Tiny VGA PMOD
    // (https://tinytapeout.com/specs/pinouts/#vga-output):
    hsync_n, bb[0], gg[0], rr[0], // [7:4] = {hbgr}
    vsync_n, bb[1], gg[1], rr[1]  // [3:0] = {vBGR}
  };

  /* USB Serial */
  usb_cdc #(
      .VENDORID              (16'h1209),
      .PRODUCTID             (16'h5454),             // https://pid.codes/1209/5454/
      .IN_BULK_MAXPACKETSIZE ('d8),
      .OUT_BULK_MAXPACKETSIZE('d8),
      .BIT_SAMPLES           (BIT_SAMPLES),
      .USE_APP_CLK           (0),
      .APP_CLK_RATIO         (BIT_SAMPLES * 12 / 2)  // BIT_SAMPLES * 12MHz / 2MHz
  ) u_usb_cdc (
      .frame_o      (),
      .configured_o (uio_out[7]),

      .app_clk_i    (clk),
      .clk_i        (clk),
      .rstn_i       (rst_n),

      .out_ready_i  (ready_for_usb_host_data),
      .out_data_o   (usb_host_data_out),
      .out_valid_o  (usb_host_data_valid),

      // Data we want to send:
      .in_data_i    (usb_in_data),
      .in_valid_i   (usb_in_valid),
      // Is the USB module ready for data:
      .in_ready_o   (usb_in_ready),

      // Main USB PHY interface:
      .tx_en_o      (usb_tx_en), // Are we in USB transmit mode, or receive mode? Controls bidir pins.
      .dp_rx_i      (uio_in[0]),
      .dn_rx_i      (uio_in[1]),
      .dp_tx_o      (uio_out[0]),
      .dn_tx_o      (uio_out[1]),

      .dp_pu_o      (uio_out[2])
  );

endmodule  // tt_um_algofoogle_urish_usb_cdc
