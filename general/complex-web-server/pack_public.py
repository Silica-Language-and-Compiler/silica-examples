#!/usr/bin/env python3
"""Packs general/complex-web-server/public/ into Silica storage backings that the server reads at run time.

Silica has no files, paths or directories (transport_serialization_design.md §6.8): a program reads
bytes only through a storage carrier, a `(:store)` log on a `(:backing, path, capacity, retention)`
file ending in `.sildat`. So every file in public/ is turned into one such log, and the server opens
the log for a page when a request needs it, through a carrier it starts for that path.

What this script writes, into general/complex-web-server/__ignore__site/:

  <etag>.sildat    one log per file, named after its content (the first 16 hex digits of its
                   SHA-256): the file's bytes, cut into chunks of at most 3000 bytes on UTF-8
                   character boundaries, one stored string per chunk. Two versions of a page never
                   share a name, so a reader never sees a half-written file.
  manifest.sildat  what the site holds: a first line "files <n>", then one line per file, each
                   line one record:
                       <url-path> <etag> <capacity> <size> <content-type>
                   The server reloads it every two seconds, serves only the paths it lists (a
                   request for any other path never reaches the disk) and drops a cached page when
                   its etag changes.

Every log is written to a temporary name and renamed into place, so the server, which may be reading
the manifest at that moment, sees the old file or the new one, never a mix. Logs that the new manifest
no longer names are removed.

The record layout is the one csv_to_sildat.py in ml-linear-regression explains (blocks, envelopes,
the :storage segment header, wireframe@record, an ETF string). All integers are big-endian.

usage: pack_public.py            pack once
       pack_public.py --watch    pack, then pack again whenever a file in public/ changes
"""
import hashlib
import os
import struct
import sys
import time

BLOCK = 4096
HEADER = 16
CHUNK = 3000          # bytes of a file per record; a record holds at most 4064 bytes
SCHEMA = 1            # the schema version the server accepts
ETF_FORMAT_ID = 1
MANIFEST_CAPACITY = 65536  # must match manifest_capacity() in dangerous_complex_web_server.silica

TYPES = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".json": "application/json",
    ".svg": "image/svg+xml",
    ".txt": "text/plain; charset=utf-8",
    ".md": "text/markdown; charset=utf-8",
    ".xml": "application/xml",
}

HERE = os.path.dirname(os.path.abspath(__file__))
PUBLIC = os.path.join(HERE, "public")
SITE = os.path.join(HERE, "__ignore__site")


def crc32c_table():
    table = []
    for n in range(256):
        c = n
        for _ in range(8):
            c = (c >> 1) ^ 0x82F63B78 if c & 1 else c >> 1
        table.append(c)
    return table


CRC_TABLE = crc32c_table()


def crc32c(data):
    c = 0xFFFFFFFF
    for b in data:
        c = CRC_TABLE[(c ^ b) & 0xFF] ^ (c >> 8)
    return c ^ 0xFFFFFFFF


def block_header(first_seq):
    body = struct.pack(">QI", first_seq, 1)
    return body + struct.pack(">I", crc32c(body))


def envelope(seq, payload):
    head = struct.pack(">IQ", len(payload), seq)
    return head + struct.pack(">I", crc32c(head + payload)) + payload


def stored_string(chunk):
    value = bytes([131, 109]) + struct.pack(">I", len(chunk)) + chunk      # encode((:etf), chunk)
    record = bytes([ETF_FORMAT_ID]) + struct.pack(">H", SCHEMA) + value    # wireframe@record(:etf, SCHEMA, ...)
    return struct.pack(">HH", 0, 0x8000) + record                         # wireframe@frame(..., :storage)


def chunks(data):
    """Cuts data into pieces of at most CHUNK bytes, never inside a UTF-8 character."""
    out, i = [], 0
    while i < len(data):
        j = min(i + CHUNK, len(data))
        while j < len(data) and (data[j] & 0xC0) == 0x80:
            j -= 1
        out.append(data[i:j])
        i = j
    return out


def layout(records):
    """Places the records in blocks; answers the blocks' bytes, a multiple of BLOCK long."""
    blocks, pos, seq = [], 0, 0
    for payload in records:
        rec = envelope(seq, stored_string(payload))
        if HEADER + len(rec) > BLOCK:
            raise ValueError("a record does not fit in one block")
        if not blocks or pos + len(rec) > BLOCK:
            blocks.append(bytearray(BLOCK))
            blocks[-1][0:HEADER] = block_header(seq)
            pos = HEADER
        blocks[-1][pos:pos + len(rec)] = rec
        pos += len(rec)
        seq += 1
    return b"".join(blocks) or bytes(BLOCK)


def write_atomically(path, data):
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


def site_files():
    found = []
    for root, dirs, files in os.walk(PUBLIC):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for name in sorted(files):
            if name.startswith("."):
                continue
            full = os.path.join(root, name)
            found.append(("/" + os.path.relpath(full, PUBLIC).replace(os.sep, "/"), full))
    return found


def pack():
    os.makedirs(SITE, exist_ok=True)
    lines, keep = [], {"manifest.sildat"}
    for url, full in site_files():
        data = open(full, "rb").read()
        ext = os.path.splitext(full)[1].lower()
        if ext not in TYPES:
            print(f"  skipped {url}: no content type for '{ext}'")
            continue
        if " " in url or any(b < 33 or b > 126 for b in url.encode()):
            print(f"  skipped {url}: the path must be printable ASCII without spaces")
            continue
        try:
            data.decode("utf-8")
        except UnicodeDecodeError:
            print(f"  skipped {url}: only UTF-8 text is served")
            continue
        etag = hashlib.sha256(data).hexdigest()[:16]
        backing = layout(chunks(data))
        name = etag + ".sildat"
        if not os.path.exists(os.path.join(SITE, name)):
            write_atomically(os.path.join(SITE, name), backing)
        keep.add(name)
        lines.append(f"{url} {etag} {len(backing)} {len(data)} {TYPES[ext]}")

    manifest = layout([f"files {len(lines)}\n".encode()] + [(l + "\n").encode() for l in lines])
    if len(manifest) > MANIFEST_CAPACITY:
        sys.exit(f"pack_public: the manifest needs {len(manifest)} bytes, more than {MANIFEST_CAPACITY}")
    write_atomically(os.path.join(SITE, "manifest.sildat"),
                     manifest + bytes(MANIFEST_CAPACITY - len(manifest)))

    for name in os.listdir(SITE):
        if name.endswith(".sildat") and name not in keep:
            os.remove(os.path.join(SITE, name))
    return lines


def snapshot():
    return [(url, os.stat(full).st_mtime_ns, os.stat(full).st_size) for url, full in site_files()]


def main():
    lines = pack()
    print(f"packed {len(lines)} files from {os.path.relpath(PUBLIC)} into {os.path.relpath(SITE)}")
    for line in lines:
        url, etag, _, size, ctype = line.split(" ", 4)
        print(f"  {url:<24} {int(size):>7} bytes  {etag}  {ctype}")
    if "--watch" not in sys.argv[1:]:
        return
    print("watching for changes (Ctrl-C to stop)")
    seen = snapshot()
    try:
        while True:
            time.sleep(0.5)
            now = snapshot()
            if now != seen:
                seen = now
                lines = pack()
                print(f"{time.strftime('%H:%M:%S')} repacked {len(lines)} files")
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
