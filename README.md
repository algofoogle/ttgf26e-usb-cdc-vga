![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# Minimal USB-to-VGA driver example for Tiny Tapeout

This implements a USB CDC (Serial) device that you can plug into a host PC, connect to with a terminal program, and send data to so that it updates the position of a "cursor" on an attached VGA display.

This is based on Uri Shaked's USB CDC (Serial) project for Tiny Tapeout: https://github.com/urish/tt-usbcdc-dev which in turn is a simple wrapper around [tinyfpga_bx_usbserial](https://github.com/davidthings/tinyfpga_bx_usbserial).

- [Read the documentation for project](docs/info.md)

![VGA monitor driven by updates over USB-CDC](./docs/monitor-with-usb.jpg)

## Cloning this repo

Note that this repo uses a git submodule, so be sure to clone this repo with submodule recursion.


## Local hardening

See https://tinytapeout.com/guides/local-hardening/ but note that there are differences/enhancements which means that I normally do it like this:

### Setup

```bash
# !!FIRST!! make sure you're in this repo, then...
git clone https://github.com/TinyTapeout/tt-support-tools tt
source ./env-ttgf26d.sh # This is basically equivalent to:
# mkdir ~/ttsetup@ttgf26d
# python3 -m venv ~/ttsetup@ttgf26d/venv
# source ~/ttsetup@ttgf26d/venv/bin/activate
# export PDK_ROOT=~/ttsetup@ttgf26d/pdk
# export PDK=gf180mcuD
# export LIBRELANE_TAG=3.1.0.dev8
#NOTE: Check that your prompt includes this, or similar: (ttgf26d)
pip install -r tt/requirements.txt
pip install librelane==$LIBRELANE_TAG
```

### Hardening

You can just use the usual [Tiny Tapeout local hardening](https://tinytapeout.com/guides/local-hardening/) approach if you like, but I prefer to be able to run multiple hardens and keep the results of each, and even run many in parallel. To help with that, I've got a couple of helpers that you can run like this (from the root of the repo):

```bash
src/make_tt_config.sh src/config-try-123 # Creates src/config-try-123.json that combines src/config.json with other TT defaults.
src/harden-wrapper.sh src/config-try-123.json # Creates runs/config-try-123/ and populates it with LibreLane run data during the harden.
```



## What is Tiny Tapeout?

Tiny Tapeout is an educational project that aims to make it easier and cheaper than ever to get your digital and analog designs manufactured on a real chip.

To learn more and get started, visit https://tinytapeout.com.


## Resources

- [FAQ](https://tinytapeout.com/faq/)
- [Digital design lessons](https://tinytapeout.com/digital_design/)
- [Learn how semiconductors work](https://tinytapeout.com/siliwiz/)
- [Join the community](https://tinytapeout.com/discord)
- [Build your design locally](https://www.tinytapeout.com/guides/local-hardening/)
