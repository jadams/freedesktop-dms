#!/usr/bin/env python3
"""Compress an image into a seekable .zst for delta downloads.

    seekable-zstd.py IMAGE INDEX OUTPUT

INDEX is IMAGE's desync (casync) chunk index. OUTPUT is one zstd frame per
chunk of INDEX, in order, then a seek table in zstd's seekable format (a
skippable frame, which zstd, systemd-pull and every other decoder skip). So
OUTPUT is an ordinary .zst for full downloads, and fdms-update
(files/fdms/update) can fetch just the frames of the chunks it lacks with
HTTP range requests.

Changing the output format? Regenerate files/fdms/update/internal/update/
testdata/ with the commands in its TestSeekableFixture, which checks that
fdms-update still reads it.

Frames are compressed at level 19: per-chunk frames lose little against one
frame for the whole image at that level, while the decompression speed does
not depend on it.
"""
import mmap
import os
import struct
import sys
from concurrent.futures import ProcessPoolExecutor

try:
    from compression import zstd
except ImportError:
    sys.exit("seekable-zstd.py needs Python 3.14 or newer, built with zstd")

LEVEL = 19
SKIPPABLE_MAGIC = 0x184D2A5E
SEEKABLE_MAGIC = 0x8F92EAB1
CA_FORMAT_INDEX = 0x96824D9C7B129FF9
CA_FORMAT_TABLE = 0xE75B9E112F17417D


def chunk_ends(index):
    """The end offsets of INDEX's chunks (casync's index format)."""
    data = open(index, "rb").read()
    size, kind = struct.unpack_from("<QQ", data, 0)
    if kind != CA_FORMAT_INDEX:
        sys.exit(f"{index}: not a chunk index")
    pos = size
    size, kind = struct.unpack_from("<QQ", data, pos)
    if kind != CA_FORMAT_TABLE:
        sys.exit(f"{index}: no chunk table")
    pos += 16
    ends = []
    while pos + 40 <= len(data):
        (end,) = struct.unpack_from("<Q", data, pos)
        if end == 0:  # the table's tail marker
            break
        ends.append(end)
        pos += 40
    return ends


IMAGE = None


def open_image(path):
    global IMAGE
    with open(path, "rb") as f:
        IMAGE = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)


def compress(span):
    start, end = span
    return zstd.compress(IMAGE[start:end], level=LEVEL)


def main(image, index, output):
    ends = chunk_ends(index)
    if not ends or ends[-1] != os.path.getsize(image):
        sys.exit(f"{index} does not describe {image}")
    spans = list(zip([0] + ends[:-1], ends))
    entries = []
    tmp = output + ".tmp"
    with open(tmp, "wb") as out, ProcessPoolExecutor(os.cpu_count(), initializer=open_image, initargs=(image,)) as pool:
        for (start, end), frame in zip(spans, pool.map(compress, spans, chunksize=64)):
            out.write(frame)
            entries.append(struct.pack("<II", len(frame), end - start))
        # Seek table: per frame, its compressed and decompressed size; then the
        # number of frames, a descriptor (0: no checksums) and the magic.
        table = b"".join(entries) + struct.pack("<IBI", len(entries), 0, SEEKABLE_MAGIC)
        out.write(struct.pack("<II", SKIPPABLE_MAGIC, len(table)) + table)
    os.replace(tmp, output)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
