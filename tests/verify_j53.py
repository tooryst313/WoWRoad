"""Vérifier le lecteur et la collecte dans un client simulé, avec Lupa 2.8."""

import argparse
from copy import deepcopy
import json
from pathlib import Path
import sys
from zipfile import ZipFile

sys.dont_write_bytecode = True
from verify import ROOT, scripts, verify
from route import render, validate


def row(key, kind="manual", point=None, **extra):
    result = dict(id=key, kind=kind, label=key, **extra)
    if point:
        result["point"] = point
    return result


def fixture():
    bounds = {"c": 1, "left": 2479.167, "right": -3675, "top": 266.666, "bottom": -3835.416}
    def point(x, y):
        return dict(x=x, y=y, uiMapId=1412, frame="forever", source="fixture")
    camp, antur, craft = point(43.89, 76.66), point(39.16, 81.24), point(46.18, 67.3)
    return dict(schema="wowroad.route/1", id="test-J53", name="Test", revision=3, profile={},
        frames=dict(era={}, forever={"1412": bounds}), services=[dict(kind="vendor", name="Test", point=craft)],
        groups=[
            dict(id="g11",type="camp",name="Rendus",instruction="",objectives=[
                row("exit","turnin",camp,questId=700)],craft=[
                row("learn","skill",craft,skill=393,quantity=1),
                row("stock","item",item=2304,quantity=2),
                row("gather","item",item=2318,quantity=4,tracking="collect"),
                row("price",watch="budget",item=7005,quantity=2,unitPrice=10),
                row("train",watch="recipe",recipe=3275),
                row("kit","product",craft,item=2304,recipe=2152,quantity=2,materials=[dict(item=2318,quantity=2)]),
                row("offer",point=craft,watch="accept",questId=900,skill=393,minSkill=1,minLevel=4,recipe=44),
                row("credit",watch="credit",questId=900,skill=393,minSkill=20),
                row("hand",point=craft,watch="turnin",questId=900),
                row("buy","item",craft,item=7005,quantity=2,tracking="acquire")]),
            dict(id="g12",type="camp",name="Antur",instruction="",objectives=[
                row("antur","accept",antur,questId=1656,minLevel=1)],craft=[
                row("fish","skill",craft,skill=356,quantity=1)],
                optionalAccepts=[row("map","accept",antur,questId=781,showInGroup=True,minLevel=5,itemRef="Item:4851")]),
            dict(id="g16",type="sector",name="Novices",instruction="",objectives=[
                row("nov","objective",camp,questId=99108,index=1,quantity=3)],craft=[],
                optionalTurnins=[row("plans","turnin",camp,questId=781,requires=["map"])]),
            dict(id="g19",type="sector",name="Viande",instruction="",objectives=[
                row("meat",point=camp,questId=99411,item=287505,quantity=1,index=1,watch="bag")],craft=[]),
            dict(id="g20",type="sector",name="Kyle",instruction="",objectives=[
                row("kyle","objective",camp,questId=99411,index=1,requires=["meat"])],craft=[]),
            dict(id="g21",type="camp",name="Fin",instruction="",objectives=[
                row("end","turnin",camp,questId=99411,requires=["kyle"])],craft=[])
        ])


def craft_fixture():
    sample = fixture()
    first, second, third = sample["groups"][:3]
    point = first["craft"][0]["point"]
    def collect(key, **extra):
        return row(key, "item", point, item=2318, quantity=10, tracking="collect", **extra)
    first["craft"] = [collect("older", expireWhen=dict(skill=165, minSkill=10))]
    second["craft"] = [
        collect("current"),
        row("stockA", "item", item=2318, quantity=10),
        row("stockB", "item", item=2318, quantity=10),
        row("pattern", "item", point, item=6325, quantity=1, tracking="acquire", expireWhen=dict(recipe=7751)),
        row("locked", "item", item=2589, quantity=5, tracking="collect", requires=["antur"]),
    ]
    third["craft"] = [collect("later", expireWhen=dict(recipe=7751))]
    return sample


def delivery_fixture():
    sample = fixture()
    spot = sample["groups"][0]["objectives"][0]["point"]
    source = dict(spot, ref="Object:10")
    npc = dict(spot, ref="Npc:11", x=44.5)
    ref = "Item:12"
    def objective(key, quest, **extra):
        return row(key, "objective", source, questId=quest, index=1, quantity=2, originId="Item:1",
                   refs=[ref], indexEvidence=[dict(index=1, ref=ref, quantity=2)], spawns=[source], **extra)
    def group(key, *steps):
        return dict(id=key, type="camp", name=key, instruction="", craft=[], objectives=list(steps))
    sample["groups"] = [
        group("supply",row("find","accept",source,questId=301,minLevel=1,alternatives=[npc]),
              row("normal","accept",source,questId=302,minLevel=1)),
        group("pickup",objective("get",301,requires=["find"],acquisition=True,item=12)),
        group("return",row("give","turnin",npc,questId=301,requires=["find","get"]),
              objective("collect",302,requires=["normal"],acquisition=True,item=12)),
        group("use",row("useItem","objective",npc,questId=303,index=1,quantity=1,refs=[ref],
                      originId="Object:1",requires=["give"]))]
    validate(sample)
    return sample


def remaining_fixture():
    sample = fixture()
    camp = sample["groups"][0]["objectives"][0]["point"]
    away = dict(camp, x=25)

    def group(key, kind, *actions, **fields):
        return dict(id=key, type=kind, name="Ancienne consigne", instruction="", craft=[],
                    objectives=list(actions)) | fields

    sample["groups"] = [
        group("hunt", "sector", row("caisses", "objective", camp, questId=401, index=1,
                                     quantity=10, acquisition=True, item=99, spawns=[camp])),
        group("read", "sector", row("lettre", point=camp, questId=402)),
        group("pass", "camp", point=away, optionalAccepts=[
            row("option", "accept", away, questId=407, minLevel=1)]),
        group("returns", "camp", row("lettreFin", "turnin", camp, questId=402, requires=["lettre"]),
              row("colisFin", "turnin", camp, questId=403),
              row("caissesFin", "turnin", camp, questId=401, requires=["caisses"]),
              instruction="Rends la lettre.\nVérifie les caisses.", instructionQuests=[402,401]),
        group("walk", "travel", row("pont", "arrive", away)),
        group("covered", "sector", row("courrier", "objective", away, questId=404, index=1)),
        group("visit", "camp", row("premier", "accept", camp, questId=405, minLevel=1),
              row("second", "accept", away, questId=406, minLevel=1),
              optionalAccepts=[row("bonus", "accept", camp, questId=408, minLevel=1, showInGroup=True)]),
        group("last", "sector", row("observer"), instruction="Vérifie le journal."),
    ]
    return sample


def craft_chain():
    sample = fixture()
    first, second = sample["groups"][:2]
    first["craft"].append(row("extension", watch="accept", questId=901, requires=["hand"]))
    second["craft"].append(row("later", watch="accept", questId=902, requires=["hand"]))
    validate(sample)
    return sample


def invalid_cases(sample):
    changes = [
        (2,"objectives",0,dict(contour=[[42,70],[45,72],[46,70]])),
        (3,"objectives",0,dict(indices=[1,1])),
        (0,"craft",2,dict(tool=0)),
        (0,"craft",9,dict(rewardAction="exit",rewardQuestId=701)),
        (0,"craft",0,dict(fallbackFor=False)),
        (0,"craft",2,dict(forRecipe=2152)),
        (0,"objectives",0,dict(expireWhen=dict(recipe=3275))),
        (1,"optionalAccepts",0,dict(expireWhen=dict(skill=393,minSkill=10))),
        (0,"craft",2,dict(expireWhen=None)),
        (0,"craft",2,dict(expireWhen=[dict(recipe=3275)])),
        (0,"craft",2,dict(expireWhen={})),
        (0,"craft",2,dict(expireWhen=dict(recipe=True))),
        (0,"craft",2,dict(expireWhen=dict(skill=393))),
        (0,"craft",2,dict(expireWhen=dict(skill=393,minSkill=0))),
        (0,"craft",2,dict(expireWhen=dict(skill=393,minSkill=10,recipe=3275))),
        (0,"craft",2,dict(expireWhen=dict(recipe=3275,priority=1))),
        (0,"craft",1,dict(tracking="stock?")),
        (0,"craft",2,dict(tracking=True)),
        (0,"craft",3,dict(unitPrice=0)),
        (0,"craft",3,dict(quantity=False)),
        (0,"craft",3,dict(point=sample["groups"][0]["objectives"][0]["point"])),
        (0,"craft",4,dict(recipe="3275")),
        (0,"craft",6,dict(minSkill=-1)),
        (0,"craft",6,dict(requires=["hand"])),
        (1,"objectives",0,dict(requires=["hand"])),
        (1,"craft",0,dict(requires=["hand"])),
        (0,"craft",7,dict(watch="bag")),
        (1,"optionalAccepts",0,dict(showInGroup=1)),
        (2,"optionalTurnins",0,dict(kind="accept")),
        (2,"optionalTurnins",0,dict(requires=["meat"])),
        (2,"objectives",0,dict(requires=["map"])),
        (3,"objectives",0,dict(index=0)),
        (3,"objectives",0,dict(watch="turnin")),
        (3,"objectives",0,dict(includeCredit=1)),
        (3,"objectives",0,dict(includeCredit=True,index=None)),
        (0,"craft",3,dict(tracking="acquire")),
    ]
    for g, field, i, update in changes:
        other = deepcopy(sample)
        other["groups"][g][field][i].update(update)
        try:
            validate(other)
        except ValueError:
            continue
        raise AssertionError(update)
    return len(changes)


SECTOR_CASES = ("choix", "combat-choix", "mixte")
REPORT_CASES = ("xp", "sortie_etat", "sortie_metiers", "sortie_quetes", "recettes_session", "rapport_session")
READER_CASES = ("continuité", "sacs", "quêtes", "compteurs", "vie", "sortie",
                "zéros", "reconnexion", "journal", "réserve")


def simulate(package, runtime, route, case):
    """Chaque scénario démarre avec un journal et des observations indépendants."""
    vm = runtime.LuaRuntime(encoding=None)
    ns = vm.table()
    client = (ROOT / "tests/client.lua").read_bytes()
    if case in SECTOR_CASES:
        run = vm.execute(client + b"\n" + (ROOT / "tests/secteur.lua").read_bytes(), ns)
        for module in ("Groupes", "Observations", "Navigation", "Waypoints", "WorldQuests", "Interface"):
            name = f"WoWRoad/{module}.lua"
            vm.execute(package.read(name), b"WoWRoad", ns, name=name)
        run(case.encode())
        assert vm.globals()[b"calls"] == 0, case
        return
    vm.execute(client + b"\nJ53widgets=widgets;J53jobs=destinations;J53window=windowWidgets\n", ns)
    if case in REPORT_CASES:
        # La collecte doit aussi fonctionner sans route ni interface de guidage.
        modules = ("WoWRoad/Observations.lua", "WoWRoad/ReportContext.lua", "WoWRoad/Report.lua")
    else:
        modules = scripts(package, "WoWRoad")
    for name in modules:
        source = render(route) if name == "WoWRoad/Route.lua" else package.read(name)
        vm.execute(source, b"WoWRoad", ns, name=name)
    if case in REPORT_CASES:
        vm.execute((ROOT / "tests" / (case + ".lua")).read_bytes(), ns, name=case + ".lua")
    else:
        vm.execute((ROOT / "tests/j53.lua").read_bytes(), ns, case.encode(), name="j53.lua")
    assert vm.globals()[b"calls"] == 0, f"Commande de jeu détectée pendant {case}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zip", type=Path, required=True, help="Paquet WoWRoad complet à vérifier.")
    parser.add_argument("--lupa-path", type=Path, help="Dossier contenant Lupa si nécessaire.")
    parser.add_argument("--route", type=Path, help="Rejouer aussi une route JSON fournie en option.")
    parser.add_argument("--fast", action="store_true", help="Omettre les contrôles généraux du paquet.")
    args = parser.parse_args()
    if args.lupa_path:
        sys.path.insert(0, str(args.lupa_path))
    from lupa import luajit21, lua51

    sample = fixture()
    validate(sample)
    print("Cas invalides rejetés par le contrat", invalid_cases(sample))
    departing = deepcopy(sample)
    tip = row("near", "accept", dict(x=44.89, y=76.66, uiMapId=1412, frame="forever", source="fixture"),
              questId=809, minLevel=4)
    departing["groups"].insert(0, dict(id="entry", type="camp", name="Visite", instruction="",
                                      objectives=[], craft=[], point=tip["point"], optionalAccepts=[tip]))
    validate(departing)
    with ZipFile(args.zip) as package:
        if not args.fast:
            print("Contrôles généraux", verify(package, luajit21, None, None))
        for runtime in (luajit21, lua51):
            cases = READER_CASES + REPORT_CASES + SECTOR_CASES
            for case in cases:
                simulate(package, runtime, sample, case)
            simulate(package, runtime, departing, "visite")
            simulate(package, runtime, remaining_fixture(), "actions")
            simulate(package, runtime, craft_chain(), "suite")
            for scenario in ("acquisitions", "annexes", "manuel"):
                simulate(package, runtime, delivery_fixture(), scenario)
            for scenario in ("fifo", "expiration", "activation", "affichage", "mortCraft"):
                simulate(package, runtime, craft_fixture(), scenario)
            backlog = fixture()
            backlog["groups"][0]["craft"] = [
                row("step1", "skill", skill=393, quantity=1),
                row("step2", "item", sample["groups"][0]["craft"][0]["point"],
                    item=6325, quantity=1, tracking="acquire", expireWhen=dict(recipe=7751)),
                row("step3", "skill", skill=393, quantity=2),
                row("extra", "item", item=2318, quantity=5, tracking="collect"),
            ]
            simulate(package, runtime, backlog, "attente")
            print(runtime.__name__, len(cases) + 12, "scénarios réussis")
            if args.route:
                data = json.loads(args.route.read_bytes())
                route = data.get("route", data)
                validate(route)
                simulate(package, runtime, route, "candidate")
                print(runtime.__name__, "parcours sans actions facultatives", args.route.name)


if __name__ == "__main__":
    main()
