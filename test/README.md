# USB CDC demo smoke test

This [cocotb](https://docs.cocotb.org/en/stable/)-based testbench was written by ChatGPT to implement a minimal USB host that exercises this USB CDC peripheral implementation.

When running an RTL simulation, you can either run this as-is (in which case it is VERY slow) or run it with a reduced delay between transmissions so you can get coverage much faster.

For more information on TT testing, check the [website](https://tinytapeout.com/hdl/testing/).

## RTL test

For the "authentic" version, run this and come back after an hour or so (i.e. more than 48,000,000 clock pulses)...?

```sh
make -B
```

For the much faster version, you can do (say):

```sh
USB_TIMING=fast USB_POLLS=100 DEMO_WAIT_CYCLES=960000 make -B
```

This contrives our testbench USB host timing to be much faster than normal, polls only up to 100 times (100ms) for a transmission, and reduces the delay before transmission from 48M (1 sec) to 960k (20ms).

## GL test

To prepare gatelevel simulation, first harden your project and copy `../runs/wokwi/results/final/verilog/gl/{your_module_name}.v` to `gate_level_netlist.v`.

Then, you can run a gate-level simulation test like this:

```sh
GATES=yes make -B
```

You can't speed this up much; `USB_TIMING=fast` will improve the initial USB enumeration, but `DEMO_WAIT_CYCLES` has no effect so it still has to simulate the entire duration of a 1-second delay (assuming you hardened with the defaults).


## Waveform dumping

Waveform dumping is off by default to avoid huge files.
Enable it with `make -B PLUSARGS=+waves` (or `COCOTB_PLUSARGS=+waves`).


## How does the test work?

The test models full-speed D+/D- through the TT input/output/enable pins,
checks attachment, resets the bus, reads descriptors, sets address 5 and
configuration 1, then polls bulk IN endpoint 1 for `Tiny Tapeout!\r\n`.
It checks packet PID, stuffing, CRC16, data toggles and message contents.
The core advertises no ACM class capabilities, so no line-coding requests
are needed for this smoke test. SOF spacing is approximate, not compliance-grade.


## How to view the waveform file

Using GTKWave

```sh
gtkwave tb.fst tb.gtkw
```

Using Surfer

```sh
surfer tb.fst
```
