"""Vérification hors jeu des étapes de libération du journal."""
import json
import sys
import unittest
from pathlib import Path

CONTRACT = Path(__file__).resolve().parents[1] / "contract"
sys.path.insert(0, str(CONTRACT))
from route import render


class Journal(unittest.TestCase):
    def setUp(self):
        self.route = json.loads((CONTRACT / "example.json").read_bytes())
        self.rows = [
            dict(id=f"liberer-{i}", kind="abandon", label=f"Quête {i}", questId=i, requiredFree=3)
            for i in (1, 2)
        ]
        self.group = dict(id="journal", type="camp", name="Abandonner les quêtes",
                          instruction="", objectives=self.rows, craft=[])
        self.route["groups"].insert(0, self.group)
        self.next = self.route["groups"][1]["objectives"]
        self.next[:0] = [dict(id=f"prise-{i}", kind="accept", label=f"Prendre {i}", questId=i, minLevel=1)
                         for i in (3, 4, 5)]

    def test_places_deja_libres(self):
        before = json.dumps(self.route)
        lua = render(self.route)
        self.assertEqual(lua.count(b'["kind"]="abandon"'), 2)
        self.assertEqual(lua.count(b'["requiredFree"]=3'), 2)
        self.assertEqual(json.dumps(self.route), before)

    def test_lignes(self):
        for invalid in ({"questId": 2}, {"questId": False}, {"label": " "}, {"kind": "manual"},
                        {"requiredFree": 0}, {"requiredFree": True}, {"requiredFree": 1.5},
                        {"requiredFree": 2}, {"requires": []}, {"point": {}}, {"optional": True},
                        {"alternatives": []}, {"watch": "bag"}, {"id": "liberer-2"}):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                self.rows[0] = dict(self.rows[1], id="liberer-1", questId=1)
                self.rows[0].update(invalid)
                render(self.route)
        del self.rows[0]["requiredFree"]
        with self.assertRaises(ValueError):
            render(self.route)

    def test_groupe_dedie(self):
        for extra in ({"type": "sector"}, {"point": {}}, {"instructionQuests": [1]},
                      {"craft": [{}]}, {"optionalTurnins": [{}]}, {"optionalAccepts": [{}]},
                      {"objectives": [dict(id="r", kind="turnin", questId=4, label="Rendre"), *self.rows]}):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                self.route["groups"][0] = {**self.group, **extra}
                render(self.route)

    def test_aucun_credit_de_dependance(self):
        self.route["groups"][1]["objectives"][0]["requires"] = ["liberer-1"]
        with self.assertRaisesRegex(ValueError, "dépendance"):
            render(self.route)

    def test_prises_immediates_distinctes(self):
        a, b, c, other = self.next
        for rows in ([a, b], [a, other, b, c], [a, b, dict(c, questId=3)], [a, b, dict(c, questId=1)]):
            with self.subTest(rows=rows), self.assertRaisesRegex(ValueError, "prises distinctes"):
                self.next[:] = rows
                render(self.route)
        self.route["groups"].pop()
        with self.assertRaisesRegex(ValueError, "prises distinctes"):
            render(self.route)


if __name__ == "__main__":
    unittest.main()
