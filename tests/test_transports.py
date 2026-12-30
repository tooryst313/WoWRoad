"""Transport facultatif, bornes de visite et compatibilité du schéma 1."""
import json
import sys
import unittest
from pathlib import Path

CONTRACT = Path(__file__).resolve().parents[1] / "contract"
sys.path.insert(0, str(CONTRACT))
from route import render


class Transports(unittest.TestCase):
    def setUp(self):
        self.route = json.loads((CONTRACT / "example.json").read_bytes())
        self.route["frames"]["era"]["1"] = {}
        self.group = self.route["groups"][0]
        self.arrival = dict(self.group, id="fin", objectives=[dict(id="finir", kind="manual", label="Fin")])
        self.route["groups"].append(self.arrival)
        p = dict(uiMapId=1, source="exemple", x=1, y=2)
        base = dict(npc=1, point=p, afterGroup="fin")
        self.bind = dict(base, kind="bind", id="lier", label="Lier", home="inn-1", aliases=[], known=False)
        self.hearth = dict(base, kind="hearth", id="retour", label="Retour", home="inn-1", aliases=["Village"])
        self.discover = dict(base, kind="discover", id="station", label="Station", node=7, known=True)
        self.flight = dict(base, kind="flight", id="vol", label="Vol", node=8, destination=dict(p, x=42),
                           direct=True, price=0, knownFrom=True, knownTo=False, reachable=False, observedAt=1700000000)
        self.flight["from"] = 7

    def test_roundtrip(self):
        legacy = render(self.route)
        self.group["transports"] = [self.bind, self.discover]
        self.arrival["transports"] = [self.hearth, self.flight]
        before = json.dumps(self.route)
        result = render(self.route)
        for kind in ("bind", "discover", "hearth", "flight"):
            self.assertIn(f'["kind"]="{kind}"'.encode(), result)
        self.assertIn(b'["price"]=0', result)
        self.assertIn(b'["knownTo"]=false', result)
        self.assertEqual(json.dumps(self.route), before)
        del self.group["transports"], self.arrival["transports"]
        self.assertEqual(render(self.route), legacy)

    def test_invalid(self):
        for row, changes in (
            (self.bind, (dict(aliases=None), dict(aliases=[" "]), dict(known=1), dict(home=""))),
            (self.hearth, (dict(requires=["lire"]), dict(questId=4), dict(watch="bag"))),
            (self.discover, (dict(node=0), dict(node=True), dict(label=""), dict(kind="arrive"))),
            (self.flight, (dict(price=-1), dict(price=2.5), dict(price=False), dict(node=7),
                           dict(direct="oui"), dict(knownFrom=0), dict(knownTo=None), dict(destination={}),
                           dict(point=None), dict(npc=0), dict(id="lire"), dict(id="fin"), dict(afterGroup="x"),
                           dict(reachable=0), dict(observedAt=True), dict(observedAt=0))),
        ):
            for change in changes:
                self.group["transports"] = [dict(row, **change)]
                with self.subTest(change=change), self.assertRaises(ValueError):
                    render(self.route)
        for key in ("from", "point", "destination", "direct", "node", "afterGroup", "reachable", "observedAt"):
            self.group["transports"] = [{k: v for k, v in self.flight.items() if k != key}]
            with self.subTest(missing=key), self.assertRaises(ValueError):
                render(self.route)

    def test_bounds_and_independence(self):
        self.arrival["transports"] = [dict(self.flight, afterGroup=self.group["id"])]
        with self.assertRaisesRegex(ValueError, "antérieur"):
            render(self.route)
        del self.arrival["transports"]
        for rows in ([self.bind, self.bind], None, {}, ["lier"]):
            self.group["transports"] = rows
            with self.assertRaises(ValueError):
                render(self.route)
        self.group["transports"] = [self.bind]
        self.arrival["objectives"][0]["requires"] = ["lier"]
        with self.assertRaisesRegex(ValueError, "dépendance"):
            render(self.route)
        del self.arrival["objectives"][0]["requires"]
        self.group["type"] = "travel"
        self.group["objectives"][0].update(kind="arrive", point=self.bind["point"])
        with self.assertRaisesRegex(ValueError, "transport hors"):
            render(self.route)

    def test_travel_approach(self):
        quay = dict(self.bind["point"], x=47)
        self.group.update(type="travel", point=quay,
                          objectives=[dict(id="quai", kind="arrive", label="Quai", point=quay)])
        flight = dict(self.flight, afterGroup=self.group["id"])
        self.group["transports"] = [flight]
        self.assertIn(b'["kind"]="flight"', render(self.route))
        for invalid in (self.bind, self.hearth, self.discover, self.flight):
            with self.subTest(kind=invalid["kind"]), self.assertRaisesRegex(ValueError, "transport hors"):
                self.group["transports"] = [invalid]
                render(self.route)
        self.group["transports"] = [flight]
        quay["transportArrival"] = True
        with self.assertRaisesRegex(ValueError, "transport hors"):
            render(self.route)


if __name__ == "__main__":
    unittest.main()
