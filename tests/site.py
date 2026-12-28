"""Offline documentation, sample and generated site checks."""
from html.parser import HTMLParser
import json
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
        parser = Page()
        parser.source = source
        parser.feed(source.read_text())
        parser.close()
    sitemap = etree.parse(site / "sitemap.xml")
    assert len(sitemap.findall("{*}url")) == len(pages)
    assert json.loads((root / "context7.json").read_text())["projectTitle"] == "blood-wayland"
    index = (site / "llms.txt").read_text()
    full = (site / "llms-full.txt").read_text()
    guides = re.findall(r"/main/(docs/[A-Z]+\.md)\)", index)
    assert "docs/API.md" in guides and len(guides) == len(set(guides))
    for path in ["README.md", "CHANGELOG.md", "ROADMAP-0.1.4.md", *guides]:
        source = root / path
        if path in guides:
            assert f"blob/main/{path})" in full
        for link in re.findall(r"\]\(([^)\s]+)\)", source.read_text()):
            check_link(source, link)
    hello = (root / "examples/hello/main.blood").read_text().strip()
    assert hello in full and hello in (root / "README.md").read_text()
    print(f"Checked {len(pages)} pages, {len(guides)} guides, local assets and hello source")
