"""Vérifier le lecteur et la collecte dans un client simulé, avec Lupa 2.8."""

import argparse
from copy import deepcopy
import json
from pathlib import Path
import sys
from zipfile import ZipFile

sys.dont_write_bytecode = True
from verify import ROOT, report_to_lua, scripts, verify
from route import lua, render, validate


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


TRANSPORT_CASES = ("visite", "liaison", "pierre", "refus", "découverte", "vol", "indisponible",
                   "interruption", "alias", "marche", "réduction", "correspondance", "sans-vue", "paiement",
                   "sans-vue-directe", "inaccessible")
CROSSING_CASES = ("traversée", "autre-continent")


def pickups_fixture(incidental=False):
    sample = fixture()
    first = sample["groups"][0]
    first["craft"] = []
    point = sample["groups"][1]["objectives"][0]["point"]
    first["optionalPickups"] = [
        row("livre", "item", point, questId=79949, item=215816, quantity=1),
        row("pendentif", "item", questId=635, item=4614, quantity=1),
    ]
    if incidental:
        first["optionalPickups"][1]["incidental"] = True
    return sample


def transport_fixture():
    sample = fixture()
    def p(x):
        return dict(x=x, y=50, uiMapId=1412, frame="forever", source="fixture")
    camp, city = p(20), p(70)
    sample["groups"] = [dict(id="g"+str(i), name="Camp", type="camp", instruction="", point=point,
                             objectives=[row("a"+str(i), point=point)], craft=[])
                        for i, point in enumerate((camp, city, camp), 1)]
    first, second, third = sample["groups"]
    first["transports"] = [
        row("lier", "bind", p(22), npc=1, home="inn-1", aliases=["Village", "Comté-de-l'Or"], afterGroup="g1"),
        row("station", "discover", p(24), npc=2, node=11, afterGroup="g1"),
    ]
    second["transports"] = [
        row("vol", "flight", p(24), npc=2, node=12, destination=p(74), direct=True,
            price=60, afterGroup="g2", **{"from": 11}),
        row("ville", "discover", p(74), npc=4, node=12, afterGroup="g2"),
        row("nouveau", "bind", p(72), npc=3, home="inn-3", aliases=["Ville"], afterGroup="g2"),
    ]
    third["transports"] = [
        row("retour", "hearth", p(22), npc=1, home="inn-1", aliases=["Village", "Comté-de-l'Or"], afterGroup="g3"),
    ]
    return sample


def crossing_fixture(pickup=False):
    sample = fixture()
    frames = sample["frames"]["forever"]
    frames["1411"] = dict(frames["1412"], c=0)

    def point(zone, x, **fields):
        return dict(x=x, y=50, uiMapId=zone, frame="forever", source="fixture", **fields)

    def flight(key, group, zone, origin, destination, x, y):
        return row(key, "flight", point(zone, x), npc=origin, node=destination,
                   destination=point(zone, y), direct=True, knownFrom=True, knownTo=True,
                   afterGroup=group, **{"from": origin})

    pier = point(1412, 70)
    landing = point(1411, 16, transportArrival=True)
    hunt, entrance = point(1411, 81), point(1411, 31)
    sample["groups"] = [
        dict(id="g1", type="travel", name="Quai", instruction="", point=pier, craft=[],
             objectives=[row("quai", "arrive", pier)],
             transports=[flight("vol", "g1", 1412, 11, 12, 24, 74)]),
        dict(id="g2", type="travel", name="Traversée", instruction="", point=landing, craft=[],
             objectives=[row("debarquer", "arrive", landing)]),
        dict(id="g3", type="sector", name="Chasse", instruction="", point=hunt, craft=[],
             objectives=[row("chasse", point=hunt)],
             transports=[flight("chasse-vol", "g3", 1411, 21, 22, 21, 76)]),
        dict(id="g4", type="travel", name="Entrée", instruction="", point=entrance, craft=[],
             objectives=[row("entree", "arrive", entrance)],
             transports=[flight("entree-vol", "g4", 1411, 22, 21, 76, 21)]),
    ]
    if pickup:
        # Le donneur et le quai ne partagent ni leur repère ni leur preuve.
        giver = point(1412, 77)
        first = sample["groups"][0]
        offer = first.pop("transports")
        offer[0]["afterGroup"] = "donneur"
        sample["groups"].insert(0, dict(id="donneur", type="camp", name="Donneur", instruction="",
            point=giver, craft=[], transports=offer,
            objectives=[row("prise", "accept", giver, questId=809, minLevel=1, classQuest=True)]))
    return sample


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
    return sample


def journal_fixture():
    sample = fixture()
    sample["groups"] = [
        dict(id="check", type="camp", name="Journal", instruction="", craft=[],
             objectives=[row("q" + str(q), "abandon", questId=q, requiredFree=2)
                         for q in (501, 502, 503)]),
        dict(id="next", type="camp", name="Après", instruction="", craft=[],
             objectives=[row("prendre", "accept", questId=601, minLevel=1),
                         row("suite", "accept", questId=602, minLevel=1)]),
    ]
    return sample


def cleanup_fixture():
    sample = journal_fixture()
    sample["groups"][:0] = [
        dict(id="journal-cleanup", journalCleanup=True, type="camp",
             name="Nettoyage facultatif du journal", instruction="", craft=[], objectives=[
                dict(id="chasse", kind="abandon", label="Les geôliers", questId=201),
                dict(id="collecte", kind="abandon", label="Les plumes", questId=202, cleanupItems=[101, 102])]),
        dict(id="camp", type="camp", name="Retour", instruction="", craft=[],
             objectives=[row("rendre", "turnin", questId=701)]),
    ]
    return sample


def journey_fixture():
    journey = journal_fixture()
    destination = fixture()["groups"][0]["objectives"][0]["point"]
    journey["groups"].insert(0, dict(id="arriver", type="travel", name="Rejoindre le camp", instruction="",
        objectives=[row("go", "arrive", destination)], craft=[]))
    return journey


def invalid_cases(sample):
    changes = [
        (0,"objectives",0,dict(classQuest=1)),
        (1,"optionalAccepts",0,dict(classQuest="true")),
        (0,"craft",6,dict(classQuest=True)),
        (0,"objectives",0,dict(kind="manual", questId=None, classQuest=True)),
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
JOURNAL_CASES = ("suffisant", "minimum", "prudence", "incertain", "rendu", "anticipation", "historique")
CLEANUP_CASES = ("partiel", "sans-cible", "collecte", "incertain", "protections", "capacite")
CLEANUP_SESSIONS = ("conserver", "recharger", "reconnecter")
REPORT_CASES = ("xp", "sortie_etat", "sortie_metiers", "sortie_quetes", "recettes_session", "rapport_session")
READER_CASES = ("continuité", "sacs", "quêtes", "compteurs", "vie", "sortie",
                "zéros", "reconnexion", "journal", "réserve")


def simulate(package, runtime, route, case, saved=None):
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
    if saved is not None:
        vm.execute(saved, name="SavedVariables-synthetiques")
    if case in REPORT_CASES:
        # La collecte doit aussi fonctionner sans route ni interface de guidage.
        modules = ("WoWRoad/Observations.lua", "WoWRoad/ReportContext.lua", "WoWRoad/Report.lua")
    else:
        modules = scripts(package, "WoWRoad")
    for name in modules:
        source = render(route) if name == "WoWRoad/Route.lua" else package.read(name)
        vm.execute(source, b"WoWRoad", ns, name=name)
    if case.startswith("transport-"):
        vm.execute((ROOT / "tests/transports.lua").read_bytes(), ns,
                   case.removeprefix("transport-").encode(), name="transports.lua")
    elif case.startswith("nettoyage-"):
        vm.execute((ROOT / "tests/nettoyage.lua").read_bytes(), ns,
                   case.removeprefix("nettoyage-").encode(), name="nettoyage.lua")
    elif case in REPORT_CASES:
        vm.execute((ROOT / "tests" / (case + ".lua")).read_bytes(), ns, name=case + ".lua")
    elif case in JOURNAL_CASES or case == "trajet-journal":
        vm.execute((ROOT / "tests/abandon.lua").read_bytes(), ns, case.encode(), name="abandon.lua")
    else:
        vm.execute((ROOT / "tests/j53.lua").read_bytes(), ns, case.encode(), name="j53.lua")
    assert vm.globals()[b"calls"] == 0, f"Commande de jeu détectée pendant {case}"
    if case in ("nettoyage-conserver", "nettoyage-recharger", "transport-départ"):
        # Aucune table ni fermeture Lua ne traverse les sessions. Le client
        # suivant ne reçoit que le texte sérialisé des deux SavedVariables.
        return "".join(f"{key} = {lua(report_to_lua(vm.globals()[key.encode()], runtime.lua_type))}\n"
                       for key in ("WoWRoadCharacter", "WoWRoadCharacterReport")).encode()


def verify_cleanup(package, runtime):
    assert b"## X-WoWRoad-Journal-Cleanup: 1" in package.read("WoWRoad/WoWRoad.toc").splitlines()
    route = cleanup_fixture()
    for case in CLEANUP_CASES:
        simulate(package, runtime, route, "nettoyage-" + case)
    saved = None
    for case in CLEANUP_SESSIONS:
        saved = simulate(package, runtime, route, "nettoyage-" + case, saved)
    return len(CLEANUP_CASES) + len(CLEANUP_SESSIONS)


def verify_journal(package, runtime):
    cleanup = verify_cleanup(package, runtime)
    for case in JOURNAL_CASES:
        simulate(package, runtime, journal_fixture(), case)
    simulate(package, runtime, journey_fixture(), "trajet-journal")
    return cleanup, len(JOURNAL_CASES) + 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zip", type=Path, required=True, help="Paquet WoWRoad complet à vérifier.")
    parser.add_argument("--lupa-path", type=Path, help="Dossier contenant Lupa si nécessaire.")
    parser.add_argument("--route", type=Path, help="Rejouer aussi une route JSON fournie en option.")
    parser.add_argument("--fast", action="store_true", help="Omettre les contrôles généraux du paquet.")
    parser.add_argument("--cleanup-only", action="store_true", help="Tester uniquement le nettoyage et la capacité du journal.")
    args = parser.parse_args()
    if args.lupa_path:
        sys.path.insert(0, str(args.lupa_path))
    from lupa import luajit21, lua51

    if args.cleanup_only:
        with ZipFile(args.zip) as package:
            for runtime in (luajit21, lua51):
                cleanup, capacity = verify_journal(package, runtime)
                print(runtime.__name__, cleanup, "cas de nettoyage et de reprise,", capacity,
                      "cas de capacité réussis, aucune commande de jeu")
        return

    sample = fixture()
    validate(sample)
    print("Cas invalides rejetés par le contrat", invalid_cases(sample))
    mixed = deepcopy(sample)
    mixed["groups"][0]["objectives"][0]["classQuest"] = True
    mixed["groups"][0]["objectives"].append(row("normal", "turnin",
        sample["groups"][0]["objectives"][0]["point"], questId=701))
    mixed["groups"][2]["objectives"][0]["classQuest"] = True
    departing = deepcopy(sample)
    tip = row("near", "accept", dict(x=44.89, y=76.66, uiMapId=1412, frame="forever", source="fixture"),
              questId=809, minLevel=4)
    departing["groups"].insert(0, dict(id="entry", type="camp", name="Visite", instruction="",
                                      objectives=[], craft=[], point=tip["point"], optionalAccepts=[tip]))
    backlog = fixture()
    backlog["groups"][0]["craft"] = [
        row("step1", "skill", skill=393, quantity=1),
        row("step2", "item", sample["groups"][0]["craft"][0]["point"],
            item=6325, quantity=1, tracking="acquire", expireWhen=dict(recipe=7751)),
        row("step3", "skill", skill=393, quantity=2),
        row("extra", "item", item=2318, quantity=5, tracking="collect"),
    ]
    # Chaque simulation crée son propre état Lua. render valide la route lors du chargement.
    cases = [
        (mixed, ("classe",)),
        (pickups_fixture(), ("ramassage", "ramassage-groupe")),
        (pickups_fixture(incidental=True), ("butin-actif",)),
        (transport_fixture(), tuple("transport-" + case for case in TRANSPORT_CASES)),
        (crossing_fixture(), tuple("transport-" + case for case in CROSSING_CASES)),
        (crossing_fixture(pickup=True), ("transport-prise",)),
        (sample, READER_CASES + REPORT_CASES + SECTOR_CASES),
        (departing, ("visite",)),
        (remaining_fixture(), ("actions",)),
        (craft_chain(), ("suite",)),
        (delivery_fixture(), ("acquisitions", "annexes", "manuel")),
        (craft_fixture(), ("fifo", "expiration", "activation", "affichage", "mortCraft")),
        (backlog, ("attente",)),
    ]
    if args.route:
        data = json.loads(args.route.read_bytes())
        route = data.get("route", data)
    with ZipFile(args.zip) as package:
        if not args.fast:
            print("Contrôles généraux", verify(package, luajit21, None, None))
        for runtime in (luajit21, lua51):
            count = sum(verify_journal(package, runtime))
            saved = simulate(package, runtime, transport_fixture(), "transport-départ")
            simulate(package, runtime, transport_fixture(), "transport-reprise", saved)
            count += 2
            for fixture_route, scenarios in cases:
                for case in scenarios:
                    simulate(package, runtime, fixture_route, case)
                    count += 1
            print(runtime.__name__, count, "scénarios réussis")
            if args.route:
                simulate(package, runtime, route, "candidate")
                print(runtime.__name__, "parcours sans actions facultatives", args.route.name)


if __name__ == "__main__":
    main()
