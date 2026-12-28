"""Recompute Desktop Ready report values from archived TSV samples."""
import csv
import math
from pathlib import Path
from statistics import median
import sys

data = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "docs/perf/desktop"


def read(stem):
    with (data / f"{stem}.tsv").open() as source:
        return list(csv.DictReader(source, delimiter="\t"))


def distribution(values):
    table = sorted(values)
    return " ".join(f"p{p}={table[math.ceil(len(table)*p/100)-1]:.3f}" for p in (50, 95, 99))


for stem in ("v013", "dispatch"):
    for variant in (["tag"] if stem == "v013" else ["owned", "reuse"]):
        for n, count in [(1, 1), (100, 1), (1, 10000)]:
            rows = [r for r in read(stem) if r.get("storage", "tag") == variant and int(r["clients"]) == n
                    and int(r["objects"]) == count]
            if not rows:
                continue
            fields = ["echo_ns_8192", "allocs", "alloc_bytes", "copies", "rss_kib", "bind_ns", "destroy_ns"]
            print(variant, n, count, {k: median(int(r[k]) for r in rows) for k in fields})

for study in ("bloodland", "port", "native", "ribelo"):
    rows = read(study)
    if study in ("native", "ribelo"):
        expected = {"Native", "C", "Blood", "Bloodland"} if study == "native" else {"Native", "C", "SDK", "bwl"}
        first = 0 if study == "native" else 1
        keys = {(str(r), a, b, n) for r in range(first, first+9)
                for a in expected for b in expected for n in ("1", "32")}
        actual = {(r["round"], r["client"], r["server"], r["batch"]) for r in rows}
        assert actual == keys and len(rows) == len(keys) and all(int(r["echo_ns_8192"]) > 0 for r in rows)
    for batch in ("1", "32"):
        for name in sorted({r["client"] for r in rows}):
            samples = [int(r["echo_ns_8192"])/8192000 for r in rows if r["batch"] == batch
                       and r["client"] == r["server"] == name]
            print(study, batch, name, f"{median(samples):.3f} us/echo")

for width in ("1920", "3840"):
    for fmt in ("XRGB8888", "ARGB8888"):
        for path in ("Rows", "Rect", "Reuse"):
            values = [int(r["ns"])/int(r["frames"])/1e6 for r in read("frames")
                      if r["width"] == width and r["format"] == fmt and r["path"] == "Path." + path]
            print(width, fmt, path, f"{median(values):.3f} ms/frame")
for field in ("callback_ns", "presentation_ns"):
    times = [int(r[field])/1e6 for r in read("pacing") if int(r[field])]
    print(field, "ms", len(times), distribution(times) if times else "unavailable")
with (data / "concurrent.tsv").open() as source:
    rows = csv.reader(source, delimiter="\t")
    header = next(rows)
    initial, connected, idle, end = [dict(zip(header[1:], map(int, next(rows)[1:]))) for _ in range(4)]
    elapsed = (end["wall_ns"]-idle["wall_ns"])/1e9
    print("idle server ticks", idle["server_cpu_ticks"]-connected["server_cpu_ticks"])
    print("active", elapsed, "seconds", round(end["checked_echoes"]/elapsed), "echoes/s")
    print("server cores", (end["server_cpu_ticks"]-idle["server_cpu_ticks"])/end["ticks_per_sec"]/elapsed)
    assert next(rows) == ["client", "checked_8192_ns"]
    print("8192 echoes/client ms", distribution([int(r[1])/1e6 for r in rows]))
