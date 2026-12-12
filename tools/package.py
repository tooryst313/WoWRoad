"""Build the standalone WoWRoad Forever add-on from the pinned Polestar tree."""
import argparse
from hashlib import file_digest
from io import BytesIO
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
POLESTAR = "5c8ae36b4b91d464b1492b80314ba8ea98f2e59f"
NAV = ("Polestar_Nav", "Polestar_Nav_EK", "Polestar_Nav_Kalimdor")
PASSIVE = (
    "addon/Polestar/Nav/GroundSafety.lua",
    "addon/Polestar/Gear/Weights.lua", "addon/Polestar/Gear/SpecData.lua", "addon/Polestar/Gear/Gear.lua",
    "addon/Polestar/QoL/Rewards.lua",
)
GEAR_NOTICE = "addon/Polestar/Gear/LICENSE-DATA.txt"
ART = ("Nav/arrow.tga", "Nav/arrow-facet.tga", "Nav/pin.tga", "Nav/ring.tga",
       "UI/qol-upgrade.tga", "UI/disc-16.tga")
LOCAL = ("addon/WoWRoad", "contract", "LICENSE", "LICENSE-EXCEPTION.md", "NOTICE.md", "VERSION")
sys.path.insert(0, str(ROOT / "contract"))
from route import render


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])


def tracked(repo, commit, paths):
    with ZipFile(BytesIO(git(repo, "archive", "--format=zip", commit, *paths))) as archive:
        return {entry.filename: archive.read(entry) for entry in archive.infolist() if not entry.is_dir()}


def before(data, marker):
    if data.count(marker) != 1:
        raise ValueError(f"Frontière du code passif introuvable : {marker!r}")
    return data.split(marker, 1)[0]


def rename_nav(source, raw):
    name = source.as_posix().replace("Polestar_Nav", "WoWRoad_Nav")
    if source.suffix not in (".lua", ".toc", ".xml"):
        return name, raw
    # Keep packed Lua strings byte-for-byte, as in the original assembler.
    head, marker, payload = (raw.partition(b"-- stylua: ignore start")
                             if source.suffix == ".lua" and ("Nav" in source.parts or source.parts[0] in NAV[1:])
                             else (raw, b"", b""))
    head = re.sub(rb"\bPolestar(?=PathData|Nav|_Nav)", b"WoWRoad", head)
    if source.name == "Path.lua":
        head = head.replace(b"Polestar and Polestar.Nav and Polestar.Nav.",
                            b"WoWRoadContext and WoWRoadContext.Nav and WoWRoadContext.Nav.")
    if source.suffix == ".toc":
        head = re.sub(rb"^## Dependencies: Polestar[ \t]*\r?$", b"## Dependencies: WoWRoad", head, flags=re.M)
        head = re.sub(rb"^(## (?:Title(?:-[^:]+)?|Group|Category):[ \t]*)Polestar", rb"\1WoWRoad", head, flags=re.M)
    return name, head + marker + payload


def assemble(polestar, output, example=None, empty=False):
    revision = git(ROOT, "rev-parse", "HEAD").decode().strip()
    local = tracked(ROOT, revision, LOCAL)
    version = local["VERSION"].decode().strip()
    toc = local["addon/WoWRoad/WoWRoad.toc"].decode("utf-8-sig").splitlines()
    if not version or f"## Version: {version}" not in toc:
        raise ValueError("VERSION et le TOC doivent annoncer la même version")
    upstream = tracked(polestar, POLESTAR, [
        "THIRD_PARTY.md", GEAR_NOTICE, *(f"addon/{name}" for name in NAV), *PASSIVE,
        *(f"addon/Polestar/Media/{name}" for name in ART),
    ])
    files = {path.removeprefix("addon/"): data for path, data in local.items() if path.startswith("addon/WoWRoad/")}
    if empty:
        files["WoWRoad/Route.lua"] = b"local _, ns = ...\nns.route = nil\n"
    else:
        route = example.read_bytes() if example else local["contract/example.json"]
        files["WoWRoad/Route.lua"] = render(json.loads(route))
    for name in ("LICENSE", "LICENSE-EXCEPTION.md", "NOTICE.md"):
        files[f"WoWRoad/{name}"] = local[name]
    files["WoWRoad/THIRD_PARTY-POLESTAR.md"] = upstream["THIRD_PARTY.md"]
    files["WoWRoad/LICENSE-GEAR-DATA.txt"] = upstream[GEAR_NOTICE]
    files["WoWRoad/SOURCE.txt"] = f"WoWRoad {revision}\nPolestar {POLESTAR}\nVersion {version}\n".encode()

    for name, raw in upstream.items():
        path = PurePosixPath(name)
        if path.parts[0] == "addon" and path.parts[1] in NAV:
            target, data = rename_nav(path.relative_to("addon"), raw)
            files[target] = data
    for name in PASSIVE[:3]:
        files["WoWRoad/" + PurePosixPath(name).name] = upstream[name]
    files["WoWRoad/Gear.lua"] = before(upstream[PASSIVE[3]], b'ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED"')
    rewards = before(upstream[PASSIVE[4]], b"local marks = {} -- reward button -> mark frame")
    files["WoWRoad/NativeRewardChoices.lua"] = rewards[rewards.index(b"local ADDON, ns = ..."):]
    for name in ART:
        files["WoWRoad/Media/" + PurePosixPath(name).name] = upstream[f"addon/Polestar/Media/{name}"]

    output.parent.mkdir(exist_ok=True, parents=True)
    with ZipFile(output, "x", ZIP_DEFLATED, compresslevel=6) as archive:
        for name, data in sorted(files.items()):
            item = ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            archive.writestr(item, data, compress_type=ZIP_DEFLATED, compresslevel=6)
    with output.open("rb") as stream:
        checksum = file_digest(stream, "sha256").hexdigest()
    output.with_suffix(".sha256").write_text(f"{checksum}  {output.name}\n", encoding="ascii")
    print(f"{output} | {len(files)} fichiers | {checksum}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--polestar", type=Path, required=True, help=f"Dépôt Git amont avec le commit {POLESTAR}")
    parser.add_argument("--out", type=Path, required=True)
    sample = parser.add_mutually_exclusive_group()
    sample.add_argument("--route", type=Path, help="Route JSON locale pour une recette privée")
    sample.add_argument("--empty", action="store_true", help="Démarrer sans route active")
    args = parser.parse_args()
    assemble(args.polestar, args.out, args.route, args.empty)
