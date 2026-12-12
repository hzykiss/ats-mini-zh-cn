#!/usr/bin/env python3
"""读取 / 校验 ATS-Mini app 镜像里的 OTA 元数据。

结构在 ats-mini/Ota.cpp 里：镜像偏移 288 处 12 字节
    uint32 magic ("ATSM") | uint16 version | uint8 format | uint8 generation
    | uint8 variant | uint8 reserved[3]

设备端 otaMetadata 决定：
  * version  —— 与 Release tag（vM.mm）比较，只有更大才会提示更新；
  * variant  —— 决定下载哪个资产（1=ospi, 2=qspi, 3=lilygo-t-embed）。

用法：
    tools/check-ota-metadata.py out/ats-mini.ino.bin
    tools/check-ota-metadata.py out/ats-mini.ino.bin --variant ospi --expect-tag v3.00
    tools/check-ota-metadata.py out/ats-mini.ino.bin --print-version
"""
import argparse
import struct
import sys

OFFSET = 288
MAGIC = b"ATSM"
VARIANTS = {1: "ospi", 2: "qspi", 3: "lilygo-t-embed"}


def read_metadata(path):
    with open(path, "rb") as f:
        head = f.read(OFFSET + 12)
    if len(head) < OFFSET + 12:
        raise SystemExit(f"{path}: 文件太短（{len(head)} 字节）")
    if head[OFFSET:OFFSET + 4] != MAGIC:
        raise SystemExit(
            f"{path}: 偏移 {OFFSET} 处没有 ATSM 标记，说明这不是 app 镜像"
            "（merged.bin / bootloader.bin 都不行）"
        )
    magic, version, fmt, gen, variant, _reserved = struct.unpack_from("<IHBBBB", head, OFFSET)
    return version, fmt, gen, variant


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("image")
    ap.add_argument("--variant", help="期望的硬件变体：ospi / qspi / lilygo-t-embed")
    ap.add_argument("--expect-tag", help="期望的版本 tag，例如 v3.00")
    ap.add_argument("--print-version", action="store_true",
                    help="只打印 vM.mm（供脚本使用）")
    args = ap.parse_args()

    version, fmt, gen, variant = read_metadata(args.image)
    tag = "v%d.%02d" % (version // 100, version % 100)
    variant_name = VARIANTS.get(variant, f"unknown-{variant}")

    if args.print_version:
        print(tag)
        return 0

    print(f"{args.image}: {tag} format={fmt} generation={gen} variant={variant_name}")
    failed = False
    if args.variant and args.variant != variant_name:
        print(f"错误：变体不符，镜像里是 {variant_name}，期望 {args.variant}", file=sys.stderr)
        failed = True
    if args.expect_tag:
        want = args.expect_tag if args.expect_tag.startswith("v") else "v" + args.expect_tag
        if want != tag:
            print(f"错误：版本不符，镜像里是 {tag}，tag 是 {want}"
                  "（请同步修改 ats-mini/Common.h 的 VER_APP）", file=sys.stderr)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
