/*
 * demo_mode.v
 *
 * Sends "Tiny Tapeout!\r\n" once per second over USB CDC.
 *
 * Author: Uri Shaked, with minor modifications by Anton Maurovic.
 */

`default_nettype none

module demo_mode #(
    parameter CLK_HZ = 48_000_000,
    parameter WAIT_CYCLES = 48_000_000 // When equal to CLK_HZ, the pause between demo transmissions is 1s.
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       enable,
    input  wire       ready_i,
    output reg  [7:0] data_o,
    output reg        valid_o
);

  localparam MSG_LEN = 16;

  reg [$clog2(WAIT_CYCLES)-1:0] timer;
  reg [3:0] char_idx;
  reg       sending;

  function [7:0] msg_char(input [3:0] idx);
    case (idx)
      4'd0:  msg_char = "A";
      4'd1:  msg_char = "n";
      4'd2:  msg_char = "t";
      4'd3:  msg_char = "o";
      4'd4:  msg_char = "n";
      4'd5:  msg_char = " ";
      4'd6:  msg_char = "M";
      4'd7:  msg_char = "a";
      4'd8:  msg_char = "u";
      4'd9:  msg_char = "r";
      4'd10: msg_char = "o";
      4'd11: msg_char = "v";
      4'd12: msg_char = "i";
      4'd13: msg_char = "c";
      4'd14: msg_char = 8'h0D; // CR: "\r";
      4'd15: msg_char = 8'h0A; // LF: "\n";
      // default: msg_char = 0;
    endcase
  endfunction

  always @(posedge clk) begin
    if (!rst_n || !enable) begin
      timer    <= 0;
      char_idx <= 0;
      sending  <= 0;
      data_o   <= 0;
      valid_o  <= 0;
    end else if (sending) begin
      if (valid_o && ready_i) begin
        valid_o <= 0;
        if (char_idx == MSG_LEN - 1) begin
          sending  <= 0;
          char_idx <= 0;
          timer    <= 0;
        end else begin
          char_idx <= char_idx + 1;
        end
      end else if (!valid_o) begin
        data_o <= msg_char(char_idx);
        valid_o <= 1;
      end
    end else begin
      valid_o <= 0;
      if (timer == WAIT_CYCLES - 1) begin
        sending <= 1;
      end else begin
        timer <= timer + 1;
      end
    end
  end

endmodule
