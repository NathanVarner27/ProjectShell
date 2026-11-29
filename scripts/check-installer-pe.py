#!/usr/bin/env python3
"""Validate PE structure and embedded application manifest."""

import argparse
import struct
import xml.etree.ElementTree as ET
from pathlib import Path


def require(condition, message):
    if not condition:
        raise ValueError(message)


def u16(data, offset):
    return struct.unpack_from("<H", data, offset)[0]


def u32(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def extract_manifest(data):
    require(data[:2] == b"MZ", "Missing DOS header")
    pe = u32(data, 0x3C)

    require(data[pe:pe + 4] == b"PE\0\0",
            "Missing PE signature")

    require(u16(data, pe + 4) == 0x8664,
            "Expected Windows x64")

    section_count = u16(data, pe + 6)
    optional_size = u16(data, pe + 20)
    optional = pe + 24

    require(u16(data, optional) == 0x20B,
            "Expected PE32+")

    require(optional_size >= 136,
            "Missing PE data directories")

    require(u32(data, optional + 108) >= 3,
            "Missing resource directory entry")

    resource_rva = u32(data, optional + 128)
    resource_size = u32(data, optional + 132)

    require(resource_rva and resource_size,
            "Missing resource directory")

    section_start = optional + optional_size

    def locate(rva, size):
        for i in range(section_count):
            section = section_start + i * 40
            address = u32(data, section + 12)
            raw_size = u32(data, section + 16)
            raw_offset = u32(data, section + 20)

            delta = rva - address

            if 0 <= delta and delta + size <= raw_size:
                offset = raw_offset + delta

                require(offset + size <= len(data),
                        "Resource exceeds file bounds")

                return offset

        raise ValueError("Invalid resource RVA")

    base = locate(resource_rva, resource_size)

    def resource_offset(relative, size):
        require(relative + size <= resource_size,
                "Resource directory exceeds bounds")
        return base + relative

    def entries(relative):
        offset = resource_offset(relative, 16)
        count = u16(data, offset + 12) + u16(data, offset + 14)
        resource_offset(relative + 16, count * 8)

        return [
            (
                u32(data, offset + 16 + i * 8),
                u32(data, offset + 20 + i * 8)
            )
            for i in range(count)
        ]

    def directory(parent, resource_id):
        matches = [
            value for name, value in entries(parent)
            if name == resource_id
        ]

        require(len(matches) == 1,
                "Required manifest resource missing or ambiguous")

        value = matches[0]

        require(value & 0x80000000,
                "Expected resource subdirectory")

        return value & 0x7FFFFFFF

    manifest_type = directory(0, 24)
    manifest_id = directory(manifest_type, 1)

    languages = entries(manifest_id)

    require(len(languages) == 1,
            "Expected exactly one manifest language")

    _, leaf = languages[0]

    require(not leaf & 0x80000000,
            "Unexpected resource directory")

    entry = resource_offset(leaf, 16)
    rva = u32(data, entry)
    size = u32(data, entry + 4)

    require(0 < size <= 1024 * 1024,
            "Invalid manifest size")

    offset = locate(rva, size)

    return data[offset:offset + size]


def validate_manifest(raw, require_dpi=False):
    root = ET.fromstring(raw.rstrip(b"\0"))

    asm1 = "{urn:schemas-microsoft-com:asm.v1}"
    asm3 = "{urn:schemas-microsoft-com:asm.v3}"

    require(root.tag == asm1 + "assembly",
            "Unexpected manifest root")

    levels = root.findall(
        f"./{asm3}trustInfo/{asm3}security/"
        f"{asm3}requestedPrivileges/"
        f"{asm3}requestedExecutionLevel"
    )

    require(len(levels) == 1,
            "Expected exactly one execution level")

    require(levels[0].get("level") == "asInvoker",
            "Expected asInvoker manifest")

    require(levels[0].get("uiAccess") == "false",
            "Expected uiAccess=false")

    if require_dpi:
        settings = (
            f"./{asm3}application/"
            f"{asm3}windowsSettings/"
        )

        legacy = root.findall(
            settings +
            "{http://schemas.microsoft.com/SMI/2005/WindowsSettings}"
            "dpiAware"
        )

        modern = root.findall(
            settings +
            "{http://schemas.microsoft.com/SMI/2016/WindowsSettings}"
            "dpiAwareness"
        )

        require(len(legacy) == 1 and
                (legacy[0].text or "").strip() == "true",
                "Expected legacy system DPI awareness")

        require(len(modern) == 1 and
                (modern[0].text or "").strip() == "system",
                "Expected system DPI awareness")


def validate_binary(data, require_dpi=False):
    validate_manifest(extract_manifest(data), require_dpi)

    for value in (
        b"KERNEL32.dll",
        b"USER32.dll",
        b"CreateProcessW"
    ):
        require(value in data,
                f"Missing launcher API reference: {value!r}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("--require-dpi", action="store_true")
    args = parser.parse_args()

    try:
        validate_binary(
            args.binary.read_bytes(),
            args.require_dpi
        )
    except (ValueError, OSError, struct.error, ET.ParseError) as exc:
        parser.exit(1, f"FAIL: {exc}\n")

    print("PASS: Windows x64 PE, API references and embedded manifest")

    if args.require_dpi:
        print("PASS: Required system DPI awareness")


if __name__ == "__main__":
    main()