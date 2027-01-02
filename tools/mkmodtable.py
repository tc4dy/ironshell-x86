import os
import struct
import sys

MODULES = [
    ("STG2", "stage2.bin", 0x1000, 0x0000, 6, 128),
    ("SNDB", "sandbox.bin", 0x0000, 0x9000, 134, 16),
    ("THEM", "theme.bin", 0x0000, 0xB000, 150, 2),
    ("FILT", "filter.bin", 0x0000, 0xC000, 152, 2),
    ("DSM ", "disasm.bin", 0x2000, 0x0000, 154, 24),
]

EXTRA = [
    ("PM32", "pm32.bin", 0x2400, 0x0000, 178, 32),
    ("ASM ", "asm.bin", 0x2800, 0x0000, 210, 16),
    ("SNAP", "snap.bin", 0x2C00, 0x0000, 226, 16),
]


def checksum(data):
    total = 0
    for i in range(0, len(data), 2):
        lo = data[i]
        hi = data[i + 1] if i + 1 < len(data) else 0
        total = (total + lo + (hi << 8)) & 0xFFFF
    return total


def build(entries, out_path):
    table = bytearray(512)
    table[0:4] = b"IRMT"
    count = 0
    off = 8
    for name, filename, seg, offset, lba, sectors in entries:
        path = os.path.join(os.getcwd(), filename)
        if not os.path.exists(path):
            continue
        data = open(path, "rb").read()
        if len(data) > sectors * 512:
            raise SystemExit("%s exceeds %d sectors" % (filename, sectors))
        table[off:off + 4] = name.encode("ascii")
        struct.pack_into("<HHHHH", table, off + 4, seg, offset, lba, sectors, checksum(data))
        off += 16
        count += 1
    table[4] = count
    if count == 0 or off > 512:
        raise SystemExit("invalid module table")
    with open(out_path, "wb") as handle:
        handle.write(table)


def main(out_path):
    entries = list(MODULES)
    for item in EXTRA:
        if os.path.exists(item[1]):
            entries.append(item)
    build(entries, out_path)


if __name__ == "__main__":
    main(sys.argv[1])
