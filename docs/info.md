## How it works

![VGA monitor driven by updates over USB-CDC](./monitor-with-usb.jpg)

This project builds on Uri Shaked's https://github.com/urish/tt-usbcdc-device which is in turn based on [tinyfpga_bx_usbserial](https://github.com/davidthings/tinyfpga_bx_usbserial).

My variant is a USB CDC device that a host PC can send "cursor" data to: Pack 10 bits of X position data, 10 bits of Y position data, 1 bit of luminosity, and 3 bits of colour data into 3 bytes that you transmit into the device:

* Byte 0: `xxxxxxxx`
* Byte 1: `xxyyyyyy`
* Byte 2: `yyyyLrgb`

Upon receiving the 3rd byte, it'll immediately update the position of the "cursor" (just a square with your specified colour) on an attached VGA display.


## How to test

1. Connect `usb_p` and `usb_n` pins to D+ / D- USB pins either through 68 ohm resistors or directly (the resistors are recommended, but not mandatory).
2. Connect a 1.5k ohm resistor between `dp_pu_o` and `usb_p` (D+).
3. Plug in a Tiny VGA PMOD and attach a VGA monitor.
4. Set the clock frequency to 48 MHz and reset the design.
5. Expect to see a simple XOR pattern on teh VGA display, and a black square in the top-left corner of the display.

The device should appear as a serial port on your computer, with vendor_id=1209 and product_id=5454 (https://pid.codes/1209/5454/).

Then, connect to the USB CDC serial device ("virtual COM port") with your favourite TTY program, e.g. `picocom /dev/ttyACM4` (or whatever) on Linux and expect to see it printing `Anton Maurovic` every second.

Try sending a cursor update, for example, type these 3 characters on your keyboard (they won't echo back to you): `AM-`

Upon entering the final dash, you should see a magenta square near (but not at) the middle of the screen. This is because `AM-` (0x41, 0x4D, 0x2D) when unpacked is:

* X: `0100000101` => 0x105 (261)
* Y: `0011010010` => 0x0D2 (210)
* L: `1` (bright)
* RGB: `101`

## External Hardware

USB breakout board, 1.5k ohm resistor, Tiny VGA PMOD and VGA display.
