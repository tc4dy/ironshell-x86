import os
import sys

NAMES = [
    ("stage2", "stage2.bin"),
    ("sandbox", "sandbox.bin"),
    ("theme", "theme.bin"),
    ("filter", "filter.bin"),
    ("disasm", "disasm.bin"),
]


def checksum(path):
    data = open(path, "rb").read()
    total = 0
    for i in range(0, len(data) - 1, 2):
        total = (total + data[i] + (data[i + 1] << 8)) & 0xFFFF
    return total


def main(out_path):
    lines = []
    for name, filename in NAMES:
        value = checksum(os.path.join(os.getcwd(), filename))
        lines.append("%s_checksum equ 0x%04X" % (name, value))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    open(out_path, "w").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])
