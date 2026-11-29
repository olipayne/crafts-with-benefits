"""Validate the manifest and build a reproducible WoW-installable zip."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
import re

root = Path(__file__).resolve().parents[1]
addon = root / "CraftsWithBenefits"
manifest = (addon / "CraftsWithBenefits.toc").read_text()
entries = [line for line in manifest.splitlines() if line and not line.startswith("#")]
assert set(entries) == {path.name for path in addon.glob("*.lua")}
version = re.search(r"^## Version: ([\d.]+)$", manifest, re.M)[1]
target = root / "dist" / f"CraftsWithBenefits-{version}.zip"
target.parent.mkdir(exist_ok=True)
with ZipFile(target, "w") as archive:
    for path in sorted([*addon.iterdir(), root / "LICENSE"]):
        entry = ZipInfo(f"{addon.name}/{path.name}", (2026, 1, 1, 0, 0, 0))
        entry.external_attr = 0o100644 << 16
        archive.writestr(entry, path.read_bytes(), compress_type=ZIP_DEFLATED)
print(target)
