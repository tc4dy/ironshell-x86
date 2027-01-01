import struct
import sys

RESERVED = 177
FATS = 2
FAT_SECTORS = 9
ROOT_SECTORS = 14
SECTOR = 512
ROOT_LBA = RESERVED + FATS * FAT_SECTORS
DATA_LBA = ROOT_LBA + ROOT_SECTORS


def init_fat(path):
    with open(path, "r+b") as image:
        image.seek(RESERVED * SECTOR)
        media = struct.pack("<BBB", 0xF0, 0xFF, 0xFF)
        image.write(media)
        image.seek((RESERVED + FAT_SECTORS) * SECTOR)
        image.write(media)
        image.seek(ROOT_LBA * SECTOR)
        label = b"IRONSHELL  " + bytes([0x08]) + bytes(20)
        image.write(label)
    print("  [FAT]   FAT12 tables initialized")


if __name__ == "__main__":
    init_fat(sys.argv[1])
