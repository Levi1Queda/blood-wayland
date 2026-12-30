"""Offline documentation, sample and generated site checks."""
from html.parser import HTMLParser
import csv
import hashlib
import json
from statistics import median
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.parse import unquote, urlsplit
import xml.etree.ElementTree as etree

root = Path(__file__).resolve().parents[1]


def check_link(source, raw):
    url = urlsplit(raw)
    if url.scheme or url.netloc or not url.path:
        return
    target = source.parent / unquote(url.path)
    assert target.exists(), f"{source}: missing {raw}"
    if target.is_dir() and source.suffix == ".html":
        assert (target / "index.html").is_file(), f"{target}: no index"


class Page(HTMLParser):
    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key in ("src", "href", "srcset"):
                check_link(self.source, value)
        if tag == "img":
            assert dict(attrs).get("alt"), f"{self.source}: missing alt text"


with tempfile.TemporaryDirectory() as tmp:
    site = Path(tmp) / "public"
    subprocess.run([sys.executable, root / "scripts/build-site.py", site], check=True)
    pages = list(site.rglob("*.html"))
    for source in pages:
        html = source.read_text()
        for metadata in re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S):
            json.loads(metadata)
        parser = Page()
        parser.source = source
        parser.feed(source.read_text())
        parser.close()
    comparison = (site / "wayland-libraries/index.html").read_text()
    version = re.search(r'version: "([0-9.]+)"', (root / "scan/package.blood").read_text())[1]
    assert f'"softwareVersion": "{version}"' in (site / 'index.html').read_text()
    assert f'--branch v{version} ' in comparison
    assert 'examples/headless-scale.sh' in comparison and 'read_ready(' in comparison and 'write_ready(' in comparison
    capture = json.loads((root / "docs/showcase/capture.json").read_text())
    notes = (root / "examples/notes/main.blood").read_text()
    assert capture["version"] == version, "recapture the README demo for this release"
    assert f'const SAMPLE_VERSION: str = "{version}"' in notes and "Blood Wayland  /  $SAMPLE_VERSION" in notes
    for name in ("desktop.gif", "desktop.png", "notes.png"):
        assert hashlib.sha256((site / "assets" / name).read_bytes()).hexdigest() == capture["sha256"][name], name
    skill = (root / "skills/blood-wayland/SKILL.md").read_text()
    for path in re.findall(r"`((?:tests|docs|examples|scripts|ui-adapter)/[\w./-]+)`", skill):
        assert (root / path).exists(), f"missing skill reference: {path}"
    samples = root / "docs/perf" / "0.1.6"
    for page in pages:
        for path in re.findall(rf"/blood-wayland/(?:blob/|tree/)?v{re.escape(version)}/([a-zA-Z0-9._/-]+)", page.read_text()):
            assert (root / path).exists(), f"{page}: missing {path}"
    log = (samples / "windows.log").read_text()
    sizes = re.findall(r"^buffer (\d+x\d+)$", log, re.M)
    assert len(sizes) == 10 and log.count("five frames verified before and after composition") == 2
    for scale, frame in ((125, 0), (150, 2), (100, 4)):
        panel = comparison.split(f'class="scale-view at{scale}">', 1)[1].split("<p>", 1)[0]
        expected = [sizes[i].replace("x", " × ") for i in (frame, frame + 5)]
        assert re.findall(r"<span>(.*?)</span>", panel) == expected
        assert f'id="s{scale}"' in comparison and f'for="s{scale}"' in comparison
    samples = samples.parent / "0.1.8"
    with (samples / "echo.tsv").open() as data:
        rows = list(csv.DictReader(data, delimiter="\t"))
    # The 0.1.5 report must work independently of any legacy TSV files.
    report = subprocess.check_output([sys.executable, root / "benchmarks/report.py",
                                      samples.parent / "0.1.5"], text=True)
    assert "32 Native " in report and "owned allocation range" in report
    current = subprocess.check_output([sys.executable, root / "benchmarks/report.py", samples], text=True)
    assert "1 Native " in current and "32 Native " in current
    peers = {r["client"] for r in rows}
    assert len(rows) == 648 and len(peers) == 6
    for peer in peers:
        for batch in ("1", "32"):
            values = [int(r["echo_ns_8192"]) / 8192000 for r in rows
                      if r["client"] == r["server"] == peer and r["batch"] == batch]
            assert len(values) == 9
            row = re.search(fr'<tr data-peer="{peer}">(.*?)</tr>', comparison)[1]
            assert re.findall(r"<td>(.*?)</td>", row)[int(batch == "32")] == f"{median(values):.3f}"
    # Validate the recorded candidate comparison, never a timing threshold on a CI host.
    data_dir = samples.parent / "0.1.6"
    measurements = (root / "docs/PERFORMANCE.md").read_text()
    with (data_dir / "client-abi.tsv").open() as data:
        latency = list(csv.DictReader(data, delimiter="\t"))
    assert len(latency) == 45
    for client in ("system", "candidate", "baseline"):
        values = [int(r["roundtrip_ns_8192"]) / 8192000 for r in latency if r["client"] == client]
        assert len(values) == 15 and min(values) > 0
        assert f"| {min(values):.3f} | {median(values):.3f} | {max(values):.3f} |" in measurements
    with (data_dir / "echo-paired.tsv").open() as data:
        pairs = list(csv.DictReader(data, delimiter="\t"))
    assert len(pairs) == 84
    for transport in ("Blood", "Native"):
        for batch in ("1", "32"):
            group = [r for r in pairs if r["transport"] == transport and r["batch"] == batch]
            assert sorted(int(r["round"]) for r in group) == list(range(1, 22))
            before, after = [median(int(r[k + "_ns_8192"]) for r in group) / 8192000
                             for k in ("baseline", "candidate")]
            assert f"| {batch} | {before:.3f} | {after:.3f} |" in measurements
    sitemap = etree.parse(site / "sitemap.xml")
    assert len(sitemap.findall("{*}url")) == len(pages)
    assert json.loads((root / "context7.json").read_text())["projectTitle"] == "blood-wayland"
    index = (site / "llms.txt").read_text()
    full = (site / "llms-full.txt").read_text()
    guides = re.findall(r"/main/(docs/[A-Z-]+\.md)\)", index)
    assert {"docs/API.md", "docs/UI-ADAPTER.md", "docs/CLIENT-ABI.md", "docs/VIRTUAL-OUTPUTS.md"} <= set(guides)
    assert len(guides) == len(set(guides))
    for path in ["README.md", "CHANGELOG.md", "SECURITY.md", "ROADMAP-0.1.4.md", *guides]:
        source = root / path
        if path in guides:
            assert f"blob/main/{path})" in full
        for link in re.findall(r"\]\(([^)\s]+)\)", source.read_text()):
            check_link(source, link)
    hello = (root / "examples/hello/main.blood").read_text().strip()
    assert hello in full and hello in (root / "README.md").read_text()
    print(f"Checked {len(pages)} pages, {len(guides)} guides, local assets and hello source")
