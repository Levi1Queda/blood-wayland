"""Rotate identical C roundtrips against the same system Wayland server."""
import csv
import os
from pathlib import Path
from statistics import median
import subprocess
import sys


def benchmark(out, program, libraries):
    if os.getenv("BENCH_CPU"):
        os.sched_setaffinity(0, {int(os.environ["BENCH_CPU"])})
    trials = int(os.getenv("BENCH_ROUNDS", "15"))
    if trials < 1:
        raise ValueError("BENCH_ROUNDS must be positive")
    names = ["system", "candidate", "baseline"][:len(libraries)]
    samples = {name: [] for name in names}
    with out.open("x", newline="") as stream:
        writer = csv.writer(stream, delimiter="\t", lineterminator="\n")
        writer.writerow(["round", "client", "roundtrip_ns_8192"])
        for trial in range(trials):
            for pos in range(len(names)):
                i = (trial + pos) % len(names)
                library = libraries[i]
                elapsed = int(subprocess.check_output(
                    [program, program.parent, library], timeout=15,
                    env=dict(os.environ, LD_LIBRARY_PATH=str(library.parent))))
                samples[names[i]].append(elapsed / 8192000)
                writer.writerow([trial + 1, names[i], elapsed])
    for name, values in samples.items():
        print(f"{name} median {median(values):.3f} us/roundtrip ({trials} runs)")


if __name__ == "__main__":
    benchmark(Path(sys.argv[1]), Path(sys.argv[2]), list(map(Path, sys.argv[3:])))
