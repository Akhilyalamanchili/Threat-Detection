"""Package a built WebGL demo without local feeds, evidence, or credentials."""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
web = root / ".phase4/web"
required = [web / f"index.{ext}" for ext in ("html", "js", "wasm", "pck")]
models = [root / ".tools/models" / f"{name}.pt" for name in (
    "yolo11n", "yolo11n-pose", "nagar-fire", "nagar-video"
)]
for path in required + models:
    if not path.is_file():
        raise SystemExit(f"Missing build input {path}")

target = root / ".phase4/nagar-demo.zip"
sources = [root / "phase4/requirements.txt", *models, *web.glob("index.*"),
           *(root / "phase4/web").glob("*")]
sources.extend(path for path in (root / "phase4").glob("*.py")
               if not path.name.startswith(("test_", "train_")))
with ZipFile(target.with_suffix(".part"), "w", ZIP_DEFLATED) as archive:
    for path in sorted(sources):
        archive.write(path, path.relative_to(root))
    for name in ("Dockerfile", "start.sh", "README.md"):
        archive.write(root / "deploy" / name, name)
target.with_suffix(".part").replace(target)
print(target)
