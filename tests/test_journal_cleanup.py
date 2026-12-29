"""Vérifications du préambule facultatif et des usages de quête ultérieurs."""
import json
import sys
import unittest
from pathlib import Path

CONTRACT = Path(__file__).resolve().parents[1] / "contract"
sys.path.insert(0, str(CONTRACT))
from route import render


class Cleanup(unittest.TestCase):
    def setUp(self):
        self.route = json.loads((CONTRACT / "example.json").read_bytes())
        self.route["frames"]["era"]["1"] = {}
        self.point = dict(uiMapId=1, source="exemple", x=1, y=2)
        self.next = self.route["groups"][0]
        self.rows = [dict(kind="abandon", id=f"conseil-{n}", label=f"Quête {n}", questId=n)
                     for n in (11, 12)]
        self.rows[0]["cleanupItems"] = [91, 92]
        self.group = dict(id="journal-cleanup", journalCleanup=True, type="camp",
                          name="Nettoyage facultatif du journal", instruction="", craft=[], objectives=self.rows)
        self.route["groups"].insert(0, self.group)

    def test_sans_prise_immediate(self):
        before = json.dumps(self.route)
        lua = render(self.route)
        self.assertIn(b'["journalCleanup"]=true', lua)
        self.assertIn(b'["cleanupItems"]={91,92}', lua)
        self.assertNotIn(b'requiredFree', lua)
        self.assertEqual(json.dumps(self.route), before)

    def test_premier_groupe_uniquement(self):
        groups = self.route["groups"]
        for invalid in ([self.next, self.group], [self.group], [self.group, self.group, self.next]):
            with self.subTest(groups=len(invalid)), self.assertRaises(ValueError):
                render(dict(self.route, groups=invalid))
        for fields in ({"type": "sector"}, {"id": "autre"}, {"journalCleanup": 1}, {"journalCleanup": False},
                       {"clean": True}, {"name": "Autre"}, {"instruction": "Abandonnez"}, {"objectives": []},
                       {"optionalAccepts": [{}]}, {"craft": [{}]}, {"point": self.point}):
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                groups[0] = dict(self.group, **fields)
                render(self.route)

    def test_suggestions_distinctes_sans_capacite_ni_repere(self):
        row = self.rows[0]
        for fields in ({"requiredFree": 1}, {"point": self.point}, {"questId": 12}, {"id": "conseil-12"},
                       {"questId": False}, {"label": ""}, {"requires": []}, {"kind": "manual"},
                       {"cleanupItems": []}, {"cleanupItems": [0]}, {"cleanupItems": [91, 91]},
                       {"cleanupItems": [True]}, {"cleanupItems": "91"}, {"cleanupItems": [1.5]}):
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                self.rows[0] = dict(row, **fields)
                render(self.route)

    def test_usages_proteges(self):
        primary = self.next["objectives"][0]
        for fields in ({"objectives": [dict(primary, questId=11)]},
                       {"craft": [dict(id="offre", kind="manual", watch="turnin", questId=11, label="Rendre")]},
                       {"craft": [dict(id="choix", kind="item", tracking="acquire", item=91, quantity=1,
                                       rewardQuestId=11, rewardAction="rendre", point=self.point, label="Choisir")],
                        "objectives": [dict(id="rendre", kind="turnin", questId=11, label="Rendre")]},
                       {"instructionQuests": [12]},
                       {"optionalAccepts": [dict(id="offre", kind="accept", questId=11, minLevel=1, label="Prendre")]},
                       {"optionalTurnins": [dict(id="fin", kind="turnin", questId=11, point=self.point, label="Rendre")]}):
            with self.subTest(keys=list(fields)), self.assertRaisesRegex(ValueError, "utilisée dans la suite"):
                self.route["groups"][1] = dict(self.next, **fields)
                render(self.route)

    def test_conditions_positives_et_dependances(self):
        primary = self.next["objectives"][0]
        primary.update(kind="accept", questId=21, minLevel=1)
        for field, value in (("parentQuest", 11), ("availableStartingWith", 11),
                             ("preQuestSingle", [99, -11]), ("preQuestGroup", [12])):
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "utilisée dans la suite"):
                primary["conditions"] = {field: value}
                render(self.route)
        primary["conditions"] = {"requiredSpell": 11, "nextQuestInChain": 12}
        render(self.route)
        primary["requires"] = ["conseil-11"]
        with self.assertRaisesRegex(ValueError, "dépendance"):
            render(self.route)

    def test_cleanup_items_reserve_au_preambule(self):
        self.next["objectives"][0]["cleanupItems"] = [91]
        with self.assertRaises(ValueError):
            render(self.route)


if __name__ == "__main__":
    unittest.main()
