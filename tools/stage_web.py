"""Stage only the public Flutter runtime and bundled app assets in the static site.

Run in flutter_app first:
flutter build web --release --no-web-resources-cdn --base-href=/monkey/
Then run python tools/stage_web.py at the repository root before publishing main.
"""
import shutil
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = root / "flutter_app/build/web"
target = root / "frontend/monkey"
keep = {"index.html", "manifest.json", "main.dart.js", "flutter_bootstrap.js",
        "icons/Icon-192.png", "favicon.png", "version.json"}
for sub in ("", "chromium/", "webparagraph/"):
    for ext in ("js", "wasm"):
        keep.add(f"canvaskit/{sub}canvaskit.{ext}")
for file in (source / "assets").rglob("*"):
    if file.is_file() and ((file.parent == source / "assets/assets/atlas" and file.suffix == ".webp")
                           or file.name == "NOTICES" or file.suffix in
                            {".bin", ".json", ".tsv", ".txt", ".ttf", ".otf", ".js", ".html", ".css", ".frag"}):
        keep.add(file.relative_to(source).as_posix())
if '<base href="/monkey/">' not in (source / "index.html").read_text("utf8"):
    raise SystemExit("Rebuild the website with --base-href=/monkey/")
for name in sorted(keep):
    dest = target / name
    dest.parent.mkdir(exist_ok=True, parents=True)
    shutil.copyfile(source / name, dest)
print(f"Staged {len(keep)} static files for /monkey/")
