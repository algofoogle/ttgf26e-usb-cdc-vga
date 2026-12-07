"""Small full-speed USB host for this smoke test (cocotb 2.x)."""
from cocotb.triggers import Timer, FallingEdge

OUT, IN, SETUP, SOF = 0xE1, 0x69, 0x2D, 0xA5
DATA0, DATA1, ACK, NAK = 0xC3, 0x4B, 0xD2, 0x5A
BIT = 83336  # ps; four 20834 ps clock periods


def crc(value, count, width, poly):
    r = (1 << width) - 1
    for i in range(count):
        feedback = (r ^ (value >> i)) & 1
        r >>= 1
        if feedback:
            r ^= poly
    return r ^ ((1 << width) - 1)


def token(pid, value):
    return bytes([pid]) + (value | (crc(value, 11, 5, 0x14) << 11)).to_bytes(2, 'little')


def data_packet(pid, payload):
    return bytes([pid]) + payload + crc(int.from_bytes(payload, 'little'), 8*len(payload), 16, 0xA001).to_bytes(2, 'little')


def encode(packet):
    state, ones = 1, 0
    for byte in b'\x80' + packet:
        for i in range(8):
            bit = (byte >> i) & 1
            if not bit:
                state ^= 3
            yield state
            ones = ones + 1 if bit else 0
            if ones == 6:
                state ^= 3
                yield state
                ones = 0


def decode(states):
    prev, ones, bits = 1, 0, []
    for state in states:
        assert state in (1, 2), f'Invalid USB line state {state}'
        bit = int(state == prev)
        prev = state
        if ones == 6:
            assert bit == 0, 'Invalid bit stuffing'
            ones = 0
            continue
        bits.append(bit)
        ones = ones + 1 if bit else 0
    assert len(bits) % 8 == 0 and ones != 6, 'Incomplete packet'
    raw = bytes(sum(bits[i+j] << j for j in range(8)) for i in range(0, len(bits), 8))
    assert len(raw) >= 2 and raw[0] == 0x80, f'Bad SYNC: {raw.hex()}'
    packet = raw[1:]
    assert (packet[0] & 15) ^ (packet[0] >> 4) == 15, 'Bad PID'
    if packet[0] in (DATA0, DATA1):
        assert len(packet) >= 3 and packet == data_packet(packet[0], packet[1:-2]), 'Bad CRC16'
    else:
        assert len(packet) == 1, 'Unexpected response length'
    return packet


class USBHost:
    def __init__(self, dut):
        self.d = dut
        self.address = 0
        self.frame = 0

    async def send(self, packet):
        await FallingEdge(self.d.clk)
        self.d.host_oe.value = 1
        for state in [*encode(packet), 0, 0, 1]:
            self.d.host_lines.value = state
            await Timer(BIT, unit='ps')
        self.d.host_oe.value = 0

    async def gap(self):
        await Timer(3*BIT, unit='ps')

    async def receive(self):
        # Poll at 4x bit rate, then sample at the centre of each bit.
        for _ in range(80):
            await Timer(BIT//4, unit='ps')
            if int(self.d.usb_lines.value) == 2:
                break
        else:
            raise AssertionError('USB response timeout')
        await Timer(BIT//4, unit='ps')
        states = []
        for _ in range(128):
            state = int(self.d.usb_lines.value)
            if state == 0:
                break
            states.append(state)
            await Timer(BIT, unit='ps')
        else:
            raise AssertionError('Missing EOP')
        await Timer(BIT, unit='ps')
        assert int(self.d.usb_lines.value) == 0, 'Bad EOP SE0'
        await Timer(BIT, unit='ps')
        assert int(self.d.usb_lines.value) == 1, 'Bad EOP J'
        await Timer(BIT, unit='ps')
        return decode(states)

    async def out(self, pid, endpoint, toggle, payload):
        await self.send(token(pid, self.address | endpoint << 7))
        await self.gap()
        await self.send(data_packet(toggle, payload))
        response = await self.receive()
        assert response == bytes([ACK]), f'OUT response {response.hex()}'
        await self.gap()

    async def read(self, endpoint, toggle, retries=100):
        for _ in range(retries):
            await self.send(token(IN, self.address | endpoint << 7))
            response = await self.receive()
            if response == bytes([NAK]):
                await self.gap()
                continue
            assert response[0] == toggle, f'Unexpected IN response {response.hex()}'
            await self.gap()
            await self.send(bytes([ACK]))
            await self.gap()
            return response[1:-2]
        return None

    async def control(self, setup):
        await self.out(SETUP, 0, DATA0, setup)
        length = int.from_bytes(setup[6:8], 'little')
        result = b''
        if setup[0] & 0x80:
            toggle = DATA1
            while len(result) < length:
                chunk = await self.read(0, toggle)
                assert chunk is not None, 'Control IN timeout'
                result += chunk
                toggle ^= DATA0 ^ DATA1
                if len(chunk) < 8:
                    break
            await self.out(OUT, 0, DATA1, b'')
        else:
            assert length == 0, 'Control OUT data stage not implemented'
            assert await self.read(0, DATA1) == b'', 'Missing status ZLP'
        return result

    async def sof(self):
        await self.send(token(SOF, self.frame))
        self.frame = (self.frame + 1) & 2047
        await self.gap()
