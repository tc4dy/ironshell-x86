import struct
import sys

RESERVED = 256
FATS = 2
FAT_SECTORS = 9
ROOT_SECTORS = 14
SECTOR = 512
ROOT_LBA = RESERVED + FATS * FAT_SECTORS
DATA_LBA = ROOT_LBA + ROOT_SECTORS
FAT_BYTES = FAT_SECTORS * SECTOR


def set_fat12(fat, cluster, value):
    offset = cluster + cluster // 2
    if cluster & 1:
        fat[offset] = (fat[offset] & 0x0F) | ((value << 4) & 0xF0)
        fat[offset + 1] = (value >> 4) & 0xFF
    else:
        fat[offset] = value & 0xFF
        fat[offset + 1] = (fat[offset + 1] & 0xF0) | ((value >> 8) & 0x0F)


def short_name(name):
    base, ext = name.split(".")
    return (base.ljust(8)[:8] + ext.ljust(3)[:3]).encode("ascii")


def root_entry(name, attr, cluster, size):
    entry = bytearray(32)
    entry[0:11] = short_name(name)
    entry[11] = attr
    struct.pack_into("<H", entry, 26, cluster)
    struct.pack_into("<I", entry, 28, size)
    return entry


def init_fat(path):
    samples = [
        ("HELLO.TXT", b"hello from ironshell fat12\n"),
        ("RET.BIN", bytes.fromhex("b83412cb")),
    ]
    with open(path, "r+b") as image:
        fat = bytearray(FAT_BYTES)
        fat[0:3] = b"\xf0\xff\xff"
        root = bytearray(ROOT_SECTORS * SECTOR)
        root[0:11] = b"IRONSHELL  "
        root[11] = 0x08
        next_cluster = 2
        entry_index = 1
        for name, data in samples:
            clusters = []
            for start in range(0, len(data), SECTOR):
                clusters.append(next_cluster)
                next_cluster += 1
            for i, cluster in enumerate(clusters):
                chunk = data[i * SECTOR:(i + 1) * SECTOR]
                image.seek((DATA_LBA + cluster - 2) * SECTOR)
                image.write(chunk)
                if i + 1 < len(clusters):
                    set_fat12(fat, cluster, clusters[i + 1])
                else:
                    set_fat12(fat, cluster, 0xFFF)
            root[entry_index * 32:(entry_index + 1) * 32] = root_entry(name, 0x20, clusters[0], len(data))
            entry_index += 1
        image.seek(RESERVED * SECTOR)
        image.write(fat)
        image.seek((RESERVED + FAT_SECTORS) * SECTOR)
        image.write(fat)
        image.seek(ROOT_LBA * SECTOR)
        image.write(root)
    print("  [FAT]   FAT12 tables and sample files initialized")


if __name__ == "__main__":
    init_fat(sys.argv[1])
