"""Build GitHub Pages in a new directory: python3 scripts/build-site.py OUTPUT [--release].

For a main development index, read the checkout. For a release index,
resolve every guide at the same Git tag. --release requires its clean checkout. No network access or publishing.
"""
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import urljoin

root = Path(__file__).resolve().parents[1]
release = sys.argv[2:] == ["--release"]
if len(sys.argv) != 2 and not release:
    sys.exit(__doc__)
dest = Path(sys.argv[1]).resolve()
if dest.is_relative_to(root / "site"):
    sys.exit("Choose a new directory outside site/")
index = (root / "llms.txt").read_text()
raw = "https://raw.githubusercontent.com/Levi1Queda/blood-wayland/"
if release:
    version = re.search(r'"softwareVersion": "([0-9.]+)"', (root / "site/index.html").read_text())[1]
    ref = f"refs/tags/v{version}"
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=root, text=True).strip()
    if (git("tag", "--list", f"v{version}") != f"v{version}"
            or git("rev-parse", "--verify", ref + "^{commit}") != git("rev-parse", "HEAD")
            or git("status", "--porcelain")):
        sys.exit(f"Build the release site from a clean checkout of {ref}")
    index = index.replace(raw + "main/", raw + f"v{version}/").replace(
        "blood-wayland/tree/main", f"blood-wayland/tree/v{version}").replace(
        "Native Performance development build", "Native Performance developer preview")
entries = re.findall(re.escape(raw) + r"(main|v[0-9.]+)/(docs/[A-Z]+\.md)\)", index)
tag, = {version for version, _ in entries}
sources = ["README.md"] + [path for _, path in entries]
bundle = []
for path in sources:
    doc = ((root / path).read_text() if tag == "main" else
           subprocess.check_output(["git", "show", f"{tag}:{path}"], cwd=root, text=True))
    source = f"https://github.com/Levi1Queda/blood-wayland/blob/{tag}/{path}"

    def absolute_link(match):
        url = urljoin(source, match[1])
        if url.endswith("/"):
            url = url.replace("/blob/", "/tree/")
        return f"]({url})"

    doc = re.sub(r"\]\(([^)\s]+)\)", absolute_link, doc)
    doc = re.sub(r'<img .*?alt="([^"]+)".*?>', r'\1', doc)
    bundle.append(f"{doc.strip()}\n\n[Source for {tag}]({source})")

shutil.copytree(root / "site", dest)
for image in ["desktop.gif", "desktop.png", "paint.png", "viewer.png", "notes.png", "monitor.png", "clipboard.png", "multiwindow.png"]:
    shutil.copyfile(root / "docs" / "showcase" / image, dest / "assets" / image)
shutil.copyfile(root / "examples/cube/cube.png", dest / "assets/cube.png")
shutil.copyfile(root / "examples/inspector/preview.png", dest / "assets/inspector.png")
(dest / "llms.txt").write_text(index)
(dest / "llms-full.txt").write_text("\n\n---\n\n".join(bundle) + "\n")

if release:
    # Keep the sitemap and the article date consistent with the tagged sources.
    day = git("log", "-1", "--format=%cs", ref)
    sitemap = dest / "sitemap.xml"
    sitemap.write_text(re.sub(r"<lastmod>.*?</lastmod>", f"<lastmod>{day}</lastmod>", sitemap.read_text()))
    article = dest / "wayland-libraries/index.html"
    article.write_text(re.sub(r'"dateModified": "[0-9-]+"', f'"dateModified": "{day}"', article.read_text()))
