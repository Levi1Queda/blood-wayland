"""Build GitHub Pages in a new directory: python3 scripts/build-site.py OUTPUT.

For a main development index, read the checkout. For a release index,
resolve every guide at the same Git tag. No network access or publishing.
"""
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import urljoin

root = Path(__file__).resolve().parents[1]
if len(sys.argv) != 2:
    sys.exit(__doc__)
dest = Path(sys.argv[1]).resolve()
if dest.is_relative_to(root / "site"):
    sys.exit("Choose a new directory outside site/")
index = (root / "llms.txt").read_text()
raw = "https://raw.githubusercontent.com/Levi1Queda/blood-wayland/"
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
shutil.copyfile(root / "llms.txt", dest / "llms.txt")
(dest / "llms-full.txt").write_text("\n\n---\n\n".join(bundle) + "\n")
