import os
import struct
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles
from cocotb.utils import get_sim_time
from usb_host import USBHost, DATA0, DATA1


def setup(kind, request, value=0, index=0, length=0):
    return struct.pack('<BBHHH', kind, request, value, index, length)


def describe_device(log, d):
    usb, = struct.unpack_from('<H', d, 2)
    vid, pid, release = struct.unpack_from('<HHH', d, 8)
    log.info('VID:PID = %04X:%04X; USB bcdUSB=0x%04x; device bcdDevice=0x%04x', vid, pid, usb, release)
    log.info('Device class/subclass/protocol=%02x/%02x/%02x; EP0 max packet=%d bytes; configurations=%d', *d[4:8], d[17])
    log.info('String descriptor indices: manufacturer=%d product=%d serial=%d (0=absent)', *d[14:17])


def describe_config(log, d):
    log.info('Configuration %d: %d interfaces, %d bytes, %s-powered, remote wakeup=%s, max power=%d mA', d[5], d[4], int.from_bytes(d[2:4], 'little'), 'self' if d[7]&64 else 'bus', bool(d[7]&32), d[8]*2)
    i = 0
    while i < len(d):
        n, t = d[i:i+2]
        assert n >= 2 and i+n <= len(d), 'Malformed descriptor'
        b = d[i:i+n]
        if t == 4 and n >= 9:
            log.info('Interface %d alt %d: %d endpoints; class/subclass/protocol=%02x/%02x/%02x', *b[2:8])
        elif t == 5 and n >= 7:
            log.info('Endpoint 0x%02x: EP%d %s %s, max packet=%d bytes, bInterval=%d', b[2], b[2]&15, 'IN' if b[2]&128 else 'OUT', ('control','isochronous','bulk','interrupt')[b[3]&3], int.from_bytes(b[4:6], 'little')&2047, b[6])
        elif t == 0x24 and n >= 3:
            log.info('CDC functional descriptor: %s (%s)', {0:'Header',1:'Call management',2:'ACM',6:'Union'}.get(b[2], 'Other'), b.hex(' '))
        i += n


@cocotb.test()
async def test_demo(dut):
    log = dut._log
    profile = os.getenv('USB_TIMING', 'normal')
    assert profile in ('normal', 'fast'), f'Unknown USB_TIMING: {profile}'
    fast = profile == 'fast'
    reset_us, recovery_us, address_us = (20, 20, 20) if fast else (10000, 10000, 2000)
    polls = int(os.getenv('USB_POLLS', '1100'))
    assert polls > 0
    log.info('Timing profile=%s; reset/recovery/address waits=%d/%d/%d us; max polls=%d', profile, reset_us, recovery_us, address_us, polls)
    log.info('ASIC reset; starting 48 MHz clock')
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.host_oe.value = 0
    dut.rst_n.value = 0
    cocotb.start_soon(Clock(dut.clk, 20834, unit='ps').start())
    await ClockCycles(dut.clk, 100)
    dut.rst_n.value = 1
    host = USBHost(dut)
    log.info('Waiting for USB attachment')
    if fast:
        for _ in range(200):
            if int(dut.uio_out.value) & 4:
                break
            await Timer(100, unit='us')
        await Timer(100, unit='us')  # PHY enables RX about 64 us after pull-up
    else:
        await Timer(20, unit='ms')
    assert int(dut.uio_out.value) & 4, 'No USB attachment'
    log.info('USB attachment detected; driving SE0 for %d us', reset_us)
    dut.host_lines.value = 0
    dut.host_oe.value = 1
    await Timer(reset_us, unit='us')
    dut.host_oe.value = 0
    log.info('USB reset released; waiting %d us for recovery', recovery_us)
    await Timer(recovery_us, unit='us')
    log.info('GET_DESCRIPTOR (device, 18 bytes) at address 0')
    desc = await host.control(setup(0x80, 6, 0x100, length=18))
    log.info('Device descriptor: %s', desc.hex(' '))
    assert len(desc) == 18 and desc[:2] == b'\x12\x01'
    describe_device(log, desc)
    assert desc[7] == 8 and desc[8:12] == bytes.fromhex('09125454')
    log.info('Device descriptor verified; SET_ADDRESS 5')
    await host.control(setup(0, 5, 5))
    host.address = 5
    await Timer(address_us, unit='us')
    log.info('GET_DESCRIPTOR (configuration, 67 bytes) at address 5')
    conf = await host.control(setup(0x80, 6, 0x200, length=67))
    log.info('Configuration descriptor: %s', conf.hex(' '))
    assert len(conf) == 67 and conf[:4] == b'\x09\x02\x43\x00'
    describe_config(log, conf)
    assert bytes.fromhex('07058102080000') in conf
    log.info('Configuration descriptor verified; SET_CONFIGURATION 1')
    await host.control(setup(0, 9, 1))
    log.info('SET_CONFIGURATION status stage completed; uo_out=%s', dut.uo_out.value)
    await ClockCycles(dut.clk, 100)
    log.info('After 100 clocks: uo_out=%s', dut.uo_out.value)
    log.info('GET_CONFIGURATION (diagnostic)')
    configuration = await host.control(setup(0x80, 8, length=1))
    log.info('GET_CONFIGURATION returned %r; uo_out=%s', configuration, dut.uo_out.value)
    assert configuration == b'\x01', f'USB configuration not committed: {configuration!r}'
    assert int(dut.uo_out.value) & 128, 'Not configured (uo_out[7] low)'
    log.info('USB enumeration passed')
    expected = b'Anton Maurovic\r\n'
    received = b''
    toggle = DATA0
    dots = 0
    log.info('Polling bulk IN EP1; one dot per poll round with NAK (roughly 1 ms)')
    try:
        for poll in range(polls):
            await host.sof()
            for _ in range(8):
                chunk = await host.read(1, toggle, retries=1)
                if chunk is None:
                    print('.', end='', flush=True)
                    dots += 1
                    if dots == 50:
                        print(flush=True)
                        dots = 0
                        log.info('Poll %d/%d; simulated %.3f ms; received %d/%d bytes',
                                 poll + 1, polls, float(get_sim_time(unit='ms')), len(received), len(expected))
                    break
                if dots:
                    print(flush=True)
                    dots = 0
                log.info('Bulk IN: %d bytes, %r (PID 0x%02x)', len(chunk), chunk, toggle)
                toggle ^= DATA0 ^ DATA1
                received += chunk
                assert expected.startswith(received), repr(received)
                if received == expected:
                    log.info('USB demo passed: %r', received)
                    return
            await Timer(1, unit='ms')
        raise AssertionError(f'Demo timeout: {received!r}')
    finally:
        if dots:
            print(flush=True)
