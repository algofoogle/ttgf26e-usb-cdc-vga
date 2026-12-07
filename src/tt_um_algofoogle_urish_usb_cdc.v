/*
 * tt_um_algofoogle_urish_usb_cdc.v
 * USB CDC for Tiny Tapeout
 * Author: Uri Shaked (modified by Anton Maurovic)
 */

`default_nettype none

// `define UART_EN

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
  assign uio_oe = {6'b000001, usb_tx_en, usb_tx_en};

  // Tie off unused outputs:
  assign uio_out[7:3] = 0;
`ifdef UART_EN
  assign uo_out[3:0] = 0;
  assign uo_out[6:5] = 0;
`else
  assign uo_out[6:0] = 0;
`endif

`ifdef UART_EN
  wire [7:0] uart_tx_byte;
  wire [7:0] uart_rx_byte;
  wire uart_tx_en;
  wire uart_tx_busy;
  wire uart_rx_valid;
`endif//UART_EN

  // Demo mode
  wire       demo_valid;    // Is our main module presenting valid data?
  wire [7:0] demo_data;     // The data is our main module presenting (when demo_valid).
  wire       usb_in_ready;  // Is our USB module ready to transmit?

`ifdef UART_EN
  wire       demo_enable = ui_in[0];
  wire [7:0] usb_in_data  = demo_enable ? demo_data  : uart_rx_byte;
  wire       usb_in_valid = demo_enable ? demo_valid  : uart_rx_valid;
  wire       uart_rx_read = demo_enable ? 1'b0 : usb_in_ready;
`else
  wire       demo_enable = 1'b1;
  wire [7:0] usb_in_data  = demo_data;
  wire       usb_in_valid = demo_valid;
`endif//UART_EN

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

`ifdef UART_EN
  // UART
  uart_tx #(
      .BIT_RATE(115_200),
      .CLK_HZ  (48_000_000)
  ) u_uart_tx (
      .clk         (clk),
      .resetn      (rst_n),
      .uart_tx_en  (uart_tx_en),
      .uart_tx_data(uart_tx_byte),
      .uart_txd    (uo_out[4]),
      .uart_tx_busy(uart_tx_busy)
  );

  uart_rx #(
      .BIT_RATE(115_200),
      .CLK_HZ  (48_000_000)
  ) u_uart_rx (
      .clk          (clk),
      .resetn       (rst_n),
      .uart_rxd     (ui_in[3]),
      .uart_rx_read (uart_rx_read),
      .uart_rx_valid(uart_rx_valid),
      .uart_rx_data (uart_rx_byte)
  );
`endif//UART_EN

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
      .configured_o (uo_out[7]),

      .app_clk_i    (clk),
      .clk_i        (clk),
      .rstn_i       (rst_n),
`ifdef UART_EN
      .out_ready_i  (~uart_tx_busy),
      .out_data_o   (uart_tx_byte),
      .out_valid_o  (uart_tx_en),
`else
      .out_ready_i  (1'b1), // Just pretend we're always ready: Any data we receive is dropped anyway.
      .out_data_o   (), // Data received from USB host is ignored if we don't have UART enabled.
      .out_valid_o  (),
`endif//UART_EN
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
