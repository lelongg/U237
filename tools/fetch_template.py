#!/usr/bin/env python3
"""Extract one file from Godot's export templates archive with HTTP range requests.

usage: fetch_template.py <godot_version> <template_name> <output_file>
example: fetch_template.py 4.7.1-stable linux_release.x86_64 linux_release.x86_64
"""
import struct
import sys
import urllib.request
import zlib


def fetch(url, start, end):
    request = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}"})
    with urllib.request.urlopen(request) as response:
        return response.read()


def zip64_values(extra, values):
    pos = 0
    while pos + 4 <= len(extra):
        header, length = struct.unpack("<HH", extra[pos:pos + 4])
        if header == 1:
            data, offset = extra[pos + 4:pos + 4 + length], 0
            for key in ("usize", "csize", "offset"):
                if values[key] == 0xFFFFFFFF:
                    values[key] = struct.unpack("<Q", data[offset:offset + 8])[0]
                    offset += 8
        pos += 4 + length
    return values


def main():
    version, name, output = sys.argv[1:4]
    url = (
        f"https://github.com/godotengine/godot/releases/download/{version}/"
        f"Godot_v{version}_export_templates.tpz"
    )
    request = urllib.request.Request(url, method="HEAD")
    with urllib.request.urlopen(request) as response:
        size = int(response.headers["Content-Length"])
    tail = fetch(url, size - 65536, size - 1)
    end = tail.rfind(b"PK\x05\x06")
    cd_size, cd_offset = struct.unpack("<II", tail[end + 12:end + 20])
    if cd_offset == 0xFFFFFFFF:
        end64 = tail.rfind(b"PK\x06\x06")
        cd_size, cd_offset = struct.unpack("<QQ", tail[end64 + 40:end64 + 56])
    directory = fetch(url, cd_offset, cd_offset + cd_size - 1)
    pos = 0
    while pos < len(directory):
        method = struct.unpack("<H", directory[pos + 10:pos + 12])[0]
        csize, usize = struct.unpack("<II", directory[pos + 20:pos + 28])
        name_len, extra_len, comment_len = struct.unpack("<HHH", directory[pos + 28:pos + 34])
        offset = struct.unpack("<I", directory[pos + 42:pos + 46])[0]
        entry = directory[pos + 46:pos + 46 + name_len].decode()
        extra = directory[pos + 46 + name_len:pos + 46 + name_len + extra_len]
        if entry == f"templates/{name}":
            values = zip64_values(extra, {"usize": usize, "csize": csize, "offset": offset})
            header = fetch(url, values["offset"], values["offset"] + 29)
            skip = 30 + sum(struct.unpack("<HH", header[26:30]))
            start = values["offset"] + skip
            data = fetch(url, start, start + values["csize"] - 1)
            if method == 8:
                data = zlib.decompress(data, -15)
            with open(output, "wb") as file:
                file.write(data)
            print(f"{entry}: {len(data)} bytes")
            return
        pos += 46 + name_len + extra_len + comment_len
    sys.exit(f"templates/{name} not found")


main()
