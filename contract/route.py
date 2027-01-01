"""Validation and Lua 5.1 serialization for WoWRoad routes (GPL-3.0-only)."""

import argparse
import json
import math
import re
from pathlib import Path

SCHEMA = "wowroad.route/1"
ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,127}\Z")
NORMAL = {"manual", "level", "accept", "objective", "turnin", "arrive", "abandon"}
CRAFT = {"item", "skill", "product", "manual", "book", "recipe"}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def number(value):
    return type(value) in (int, float) and math.isfinite(value)


def integer(value, minimum=1, maximum=2**53-1):
    return type(value) is int and minimum <= value <= maximum


def text(value):
    return isinstance(value, str) and bool(value.strip())


def identifier(value):
    return isinstance(value, str) and ID.fullmatch(value)


def point(value, frames, *, spawn=False):
    need(isinstance(value, dict), "Point attendu.")
    frame = value.get("frame") if spawn else value.get("frame", "era")
    map_id = value.get("uiMapId")
    need(isinstance(frame, str) and frame in frames and integer(map_id) and
         text(value.get("source")) and
         all(number(value.get(axis)) and 0 <= value[axis] <= 100 for axis in ("x", "y")) and
         (value.get("z") is None or number(value["z"])), "Coordonnées ou référentiel invalides.")
    need(spawn or str(map_id) in frames[frame], f"Carte {map_id} absente du référentiel {frame}.")


def location(row, frames, kind):
    need("contour" not in row, "Les zones dessinées ne sont pas prises en charge. Utilisez les positions de l’objectif.")
    alternatives, path = row.get("alternatives", []), row.get("path", [])
    need(isinstance(alternatives, list) and isinstance(path, list), "Liste de repères attendue.")
    if "point" in row:
        point(row["point"], frames)
    for position in alternatives + path:
        point(position, frames)
    if "point" not in row:
        need(kind != "arrive", "Arrivée sans repère.")
    if path:
        need(kind == "arrive" and len(path) >= 2 and row.get("point") == path[-1],
             "La destination doit terminer le sentier orienté.")
    if "spawns" in row:
        need((kind == "objective" or kind == "manual" and integer(row.get("questId"))) and isinstance(row["spawns"], list), "Spawns invalides.")
        for position in row["spawns"]:
            point(position, frames, spawn=True)


def watch_fields(row, craft):
    """Validate the observation and acquisition fields of each action."""
    key, kind = row["id"], row["kind"]
    mode = row.get("watch")
    if "expireWhen" in row:
        condition = row["expireWhen"]
        error = f"{key} — condition expireWhen invalide."
        need(craft and isinstance(condition, dict), error)
        if "afterGroup" in condition:
            need(kind == "manual" and not {"watch", "tracking", "questId"} & row.keys() and
                 identifier(condition["afterGroup"]) and
                 condition.keys() <= {"afterGroup", "onArrival", "departureYards"} and
                 ("onArrival" not in condition or condition["onArrival"] is True), error)
            if "departureYards" in condition:
                need(condition.get("onArrival") and "point" in row and integer(condition["departureYards"]), error)
        else:
            need(set(condition) in ({"recipe"}, {"skill", "minSkill"}) and
                 all(integer(value) for value in condition.values()), error)
    if "tracking" in row:
        need(craft and kind == "item" and row["tracking"] in ("collect", "acquire") and
             "recipe" not in row, f"{key} — suivi de stock invalide.")
        if "tool" in row:
            need(integer(row["tool"]), f"{key} — outil invalide.")
    if "fallbackFor" in row:
        need(craft and kind == "skill" and integer(row["fallbackFor"]) and "point" in row,
             f"{key} — maître de repli invalide.")
    if "forRecipe" in row:
        need(craft and integer(row["forRecipe"]) and (mode == "budget" or row.get("tracking") == "acquire"),
             f"{key} — achat de patron invalide.")
    if "rewardQuestId" in row or "rewardAction" in row:
        need(craft and integer(row.get("rewardQuestId")) and
             ((kind == "book" and "rewardAction" not in row) or
              (row.get("tracking") == "acquire" and identifier(row.get("rewardAction")) and "point" in row)),
             f"{key} — référence de récompense invalide.")
    if "unitPrice" in row:
        need(mode == "budget", f"{key} — prix sans budget.")
    if "includeCredit" in row:
        need(mode == "bag" and type(row["includeCredit"]) is bool and integer(row.get("index")),
             f"{key} — prise en compte du crédit sans correspondance native.")
    if "indices" in row:
        indices = row["indices"]
        need(mode == "bag" and "index" not in row and "includeCredit" not in row and
             isinstance(indices, list) and all(integer(i) for i in indices) and
             len(indices) > 1 and len(set(indices)) == len(indices) == row.get("quantity"),
             f"{key} — il faut un crédit natif distinct par unité consommée.")
    if "watch" not in row:
        return
    valid = {"accept", "turnin", "credit", "recipe", "budget"} if craft else {"bag"}
    need(kind == "manual" and isinstance(mode, str) and mode in valid,
         f"{key} — observation incompatible avec ce panneau.")
    def positive(*names):
        for name in names:
            need(integer(row.get(name)), f"{key} — {name} absent ou invalide.")
    if mode in {"bag", "accept", "turnin", "credit"}:
        positive("questId")
    else:
        need("questId" not in row, f"{key} — quête inattendue.")
    if mode in {"bag", "budget"}:
        positive("item", "quantity")
    if mode == "budget":
        positive("unitPrice")
        need(integer(row["quantity"] * row["unitPrice"]) and "point" not in row,
             f"{key} — budget hors limites ou associé à un déplacement.")
    if mode == "recipe" or "recipe" in row:
        need(mode in {"recipe", "accept"}, f"{key} — recette inattendue.")
        positive("recipe")
    if "index" in row:
        need(mode in {"bag", "credit"}, f"{key} — indice inattendu.")
        positive("index")
    if "quantity" in row and mode not in {"bag", "budget"}:
        need(mode == "credit", f"{key} — quantité inattendue.")
        positive("quantity")
    if "skill" in row or "minSkill" in row:
        need(mode in {"accept", "credit", "turnin", "recipe"}, f"{key} — compétence inattendue.")
        positive("skill", "minSkill")
    if "minLevel" in row:
        need(integer(row["minLevel"], 0, 60), f"{key} — niveau minimal invalide.")


def action(row, kinds, seen, prior, frames, *, cleanup=False):
    need(isinstance(row, dict), "Action attendue.")
    key, kind = row.get("id"), row.get("kind")
    need(identifier(key) and key not in seen and text(row.get("label")), f"Identité d’action invalide ou répétée : {key}.")
    need(isinstance(kind, str) and kind in kinds, f"{key} — type d’action invalide.")
    if "classQuest" in row:
        need(kinds != CRAFT and kind in {"accept", "objective", "manual", "turnin"}
             and integer(row.get("questId")) and type(row["classQuest"]) is bool,
             f"{key} — marqueur de quête de classe invalide.")
    watch_fields(row, kinds == CRAFT)
    requires = row.get("requires", [])
    need(isinstance(requires, list) and all(isinstance(dep, str) and dep in prior for dep in requires),
         f"{key} — dépendance manquante ou placée après cette action.")
    if kind in {"accept", "objective", "turnin", "abandon"}:
        need(integer(row.get("questId")), f"{key} — identifiant de quête invalide.")
    if cleanup or "cleanupItems" in row:
        need(cleanup and kind == "abandon" and row.keys() <= {"id", "kind", "questId", "label", "cleanupItems"},
             f"{key} — suggestion de nettoyage facultatif invalide.")
        if "cleanupItems" in row:
            items = row["cleanupItems"]
            need(isinstance(items, list) and items and all(integer(item) for item in items)
                 and len(set(items)) == len(items), f"{key} — objets de collecte invalides ou répétés.")
    elif kind == "abandon":
        need(set(row) == {"id", "kind", "questId", "label", "requiredFree"} and integer(row["requiredFree"]),
             f"{key} — abandon manuel sans repère, avec un nombre positif de places libres requis.")
    else:
        need("requiredFree" not in row, f"{key} — requiredFree est réservé à l’abandon manuel.")
    if kind == "accept":
        need(integer(row.get("minLevel"), 0, 60), f"{key} — niveau minimal invalide.")
    if kind == "objective":
        need(integer(row.get("index")), f"{key} — indice natif invalide.")
    if kind == "level":
        need(integer(row.get("quantity"), 1, 60), f"{key} — niveau invalide.")
    if kind in {"item", "product", "book", "recipe"}:
        need(integer(row.get("item")), f"{key} — objet métier invalide.")
    if kind in {"product", "recipe"}:
        need(integer(row.get("recipe")), f"{key} — recette invalide.")
    if kind in {"item", "product", "skill"}:
        need(integer(row.get("quantity")), f"{key} — quantité invalide.")
    if "minSkill" in row and row.get("tracking"):
        need(integer(row["minSkill"]), f"{key} — seuil de compétence invalide.")
    if kind in {"book", "skill"} or row.get("minSkill") is not None:
        need(integer(row.get("skill")), f"{key} — compétence invalide.")
    if kind == "book":
        need(integer(row.get("cap")) and integer(row.get("minLevel"), 0, 60), f"{key} — seuil du livre invalide.")
    if kind == "product" or kind == "item" and row.get("recipe") is not None:
        materials = row.get("materials")
        need(isinstance(materials, list) and all(isinstance(m, dict) and integer(m.get("item")) and
             integer(m.get("quantity")) for m in materials), f"{key} — composants invalides.")
    location(row, frames, kind)
    seen.add(key)


def transport(row, seen, frames):
    """Un transport est facultatif et ne peut devenir une dépendance."""
    need(isinstance(row, dict), "Transport attendu.")
    key, kind = row.get("id"), row.get("kind")
    need(identifier(key) and key not in seen and text(row.get("label")),
         f"Identité de transport invalide ou répétée : {key}.")
    error = f"{key} — données de transport invalides."
    need(integer(row.get("npc")) and identifier(row.get("afterGroup")), error)
    point(row.get("point"), frames)
    fields = {"id", "kind", "label", "point", "npc", "afterGroup"}
    if kind in ("bind", "hearth"):
        fields.update(("home", "aliases"))
        aliases = row.get("aliases")
        need(identifier(row.get("home")) and isinstance(aliases, list) and all(text(s) for s in aliases), error)
    else:
        fields.add("node")
        need(kind in ("discover", "flight") and integer(row.get("node")), error)
    if kind in ("bind", "discover"):
        fields.add("known")
        need("known" not in row or type(row["known"]) is bool, error)
    if kind == "flight":
        fields.update(("from", "destination", "direct", "price", "knownFrom", "knownTo", "reachable", "observedAt"))
        need(integer(row.get("from")) and row["from"] != row["node"] and type(row.get("direct")) is bool
             and ("price" not in row or integer(row["price"], 0))
             and all(type(row[name]) is bool for name in ("knownFrom", "knownTo") if name in row), error)
        if "reachable" in row or "observedAt" in row:
            need(type(row.get("reachable")) is bool and integer(row.get("observedAt")), error)
        point(row.get("destination"), frames)
    need(row.keys() <= fields, error)
    seen.add(key)


def check_cleanup_uses(group, suggested):
    """Un conseil facultatif ne doit pas viser une quête utilisée par la suite."""
    refs = list(group.get("instructionQuests", []))
    for field in ("objectives", "craft", "optionalAccepts", "optionalTurnins", "optionalPickups"):
        for row in group.get(field, []):
            refs.extend(row[key] for key in ("questId", "rewardQuestId") if key in row)
            conditions = row.get("conditions", {})
            need(isinstance(conditions, dict), f"{row['id']} — conditions de quête invalides.")
            for key in ("preQuestSingle", "preQuestGroup", "parentQuest", "availableStartingWith"):
                if key in conditions:
                    value = conditions[key]
                    refs.extend(value if isinstance(value, list) else [value])
    for ref in refs:
        need(type(ref) is int and abs(ref) not in suggested,
             f"{group['id']} — quête du nettoyage facultatif utilisée dans la suite ou référence invalide ({ref}).")


def validate(route):
    need(isinstance(route, dict) and route.get("schema") == SCHEMA and identifier(route.get("id")) and
         text(route.get("name")) and integer(route.get("revision")), "Enveloppe de route WoWRoad invalide.")
    profile, frames, services, groups = (route.get(key) for key in ("profile", "frames", "services", "groups"))
    need(isinstance(profile, dict), "Profil de route attendu.")
    for key in ("race", "playerClass", "faction"):
        need(key not in profile or text(profile[key]), "Restriction de profil invalide.")
    need(isinstance(frames, dict) and all(isinstance(x, dict) for x in frames.values()) and
         {"era", "forever"} <= frames.keys(), "Référentiels Era et Forever requis.")
    need(isinstance(groups, list) and groups, "La route doit contenir au moins un groupe.")
    need(isinstance(services, list), "Liste de services attendue.")
    for service in services:
        need(isinstance(service, dict) and text(service.get("kind")) and text(service.get("name")),
             "Service invalide.")
        point(service.get("point"), frames)

    seen, prior, offered, craft_returns = set(), set(), set(), set()
    group_index, bounds, journal = {}, [], []
    cleanup_ids = set()
    for index, group in enumerate(groups):
        need(isinstance(group, dict), "Groupe attendu.")
        group_id = group.get("id")
        need(identifier(group_id) and group_id not in seen and group.get("type") in ("camp", "sector", "travel"),
             f"Groupe invalide ou répété : {group_id}.")
        need(text(group.get("name")) and isinstance(group.get("instruction"), str), f"{group_id} — texte du groupe invalide.")
        if "instructionQuests" in group:
            ids = group["instructionQuests"]
            need(isinstance(ids, list) and len(ids) == len(group["instruction"].split("\n"))
                 and all(integer(q) for q in ids), f"{group_id} — consignes sans quête correspondante.")
        if "point" in group:
            point(group["point"], frames)
        seen.add(group_id)
        group_index[group_id] = index
        objectives, craft, optional = (group.get("objectives"), group.get("craft"), group.get("optionalAccepts", []))
        turnins = group.get("optionalTurnins", [])
        pickups = group.get("optionalPickups", [])
        transports = group.get("transports", [])
        need(all(isinstance(rows, list) for rows in (objectives, craft, optional, turnins, pickups, transports)),
             f"{group_id} — listes d’actions invalides.")
        if "journalCleanup" in group:
            need(index == 0 and group_id == "journal-cleanup" and group["journalCleanup"] is True
                 and group["type"] == "camp" and group["name"] == "Nettoyage facultatif du journal"
                 and group["instruction"] == "" and objectives and not craft
                 and set(group) == {"id", "type", "name", "instruction", "objectives", "craft", "journalCleanup"},
                 f"{group_id} — le nettoyage facultatif exige un premier camp dédié sans repère.")
            for row in objectives:
                action(row, {"abandon"}, seen, prior, frames, cleanup=True)
                need(row["questId"] not in cleanup_ids, f"{group_id} — suggestion de quête répétée.")
                cleanup_ids.add(row["questId"])
            # Les conseils ne font partie d’aucune dépendance et ne libèrent aucune place prévue.
            continue
        if not objectives:
            need(group["type"] == "camp" and optional and not turnins and not craft and "point" in group,
                 f"{group_id} — passage facultatif sans camp local.")
            for row in optional:
                need(isinstance(row, dict) and isinstance(row.get("point"), dict) and
                     all(row["point"].get(k) == group["point"].get(k)
                         for k in ("uiMapId", "frame", "x", "y", "z", "phase")),
                     f"{group_id} — prise hors du passage facultatif.")
        if group["type"] == "travel":
            need(isinstance(objectives[0], dict) and objectives[0].get("kind") == "arrive",
                 f"{group_id} — le trajet doit commencer par une arrivée.")
        abandon = any(isinstance(row, dict) and row.get("kind") == "abandon" for row in objectives)
        if pickups:
            need(objectives and not abandon,
                 f"{group_id} — ramassage facultatif hors d’un groupe actif.")
            for row in pickups:
                action(row, {"item"}, seen, prior, frames)
                need(integer(row.get("questId")) and
                     row.keys() <= {"id", "kind", "questId", "item", "quantity", "label", "point", "incidental"} and
                     ("incidental" not in row or row["incidental"] is True),
                     f"{group_id} — ramassage facultatif invalide.")
        if transports:
            need(objectives and not abandon, f"{group_id} — transport hors d’un groupe actif.")
            for row in transports:
                transport(row, seen, frames)
                if group["type"] == "travel":
                    # L'approche peut se faire en vol. La traversée reste obligatoire.
                    destination = objectives[0].get("point")
                    need(row["kind"] == "flight" and row["afterGroup"] == group_id
                         and isinstance(destination, dict) and not destination.get("transportArrival"),
                         f"{group_id} — transport hors d’une approche terrestre.")
                bounds.append((row["id"], index, row["afterGroup"], "afterGroup"))
        if abandon:
            need(group["type"] == "camp" and not craft and not optional and not turnins and
                 "point" not in group and "instructionQuests" not in group,
                 f"{group_id} — les abandons exigent un camp dédié sans repère ni activité annexe.")
        for row in objectives:
            need(isinstance(row, dict) and not row.get("optional"), "Ligne bloquante facultative.")
            need("showInGroup" not in row, "Affichage de prise facultative sur une ligne principale.")
            action(row, NORMAL, seen, prior, frames)
            if abandon:
                # The player can make room without dropping any of these quests.
                # No later action may rely on a particular abandonment.
                need(row["kind"] == "abandon" and row["requiredFree"] == objectives[0]["requiredFree"],
                     f"{group_id} — abandons seuls et même nombre de places libres pour tout le groupe.")
            else:
                prior.add(row["id"])
        if abandon:
            suggested = {row["questId"] for row in objectives}
            need(len(suggested) == len(objectives),
                 f"{group_id} — quête à abandonner répétée.")
            journal.append((index, suggested, objectives[0]["requiredFree"]))
        rewards = {row["id"]: row["questId"] for row in objectives if row["kind"] == "turnin"}
        choices = {}
        for row in craft:
            need(isinstance(row, dict) and "showInGroup" not in row,
                 f"{group_id} — ligne de métier invalide ou affichage réservé aux prises.")
            # Only a conditional profession offer can follow a previous
            # optional hand-in. No required action can rely on that result.
            allowed = prior | craft_returns if row.get("watch") == "accept" else prior
            action(row, CRAFT, seen, allowed, frames)
            end = row.get("expireWhen", {}).get("afterGroup")
            if end:
                bounds.append((row["id"], index, end, "expireWhen.afterGroup"))
            if row.get("watch") == "turnin":
                craft_returns.add(row["id"])
            if "rewardAction" in row:
                turn = row["rewardAction"]
                need(rewards.get(turn) == row["rewardQuestId"] and turn not in choices,
                     f"{group_id} — récompense répétée ou sans rendu correspondant.")
                choices[turn] = row["item"]
            if row["kind"] == "book" and "rewardQuestId" in row:
                need(any(choices.get(dep) == row["item"] and rewards.get(dep) == row["rewardQuestId"]
                         for dep in row.get("requires", [])), f"{group_id} — lecture sans choix du livre au rendu.")
        for row in optional:
            action(row, {"accept"}, seen, prior | offered, frames)
            if "showInGroup" in row:
                need(type(row["showInGroup"]) is bool and objectives and "point" in row,
                     f"{group_id} — offre distante sans groupe actif ou sans position.")
            offered.add(row["id"])
        for row in turnins:
            action(row, {"turnin"}, seen, prior | offered, frames)
            need("point" in row and "showInGroup" not in row,
                 f"{group_id} — rendu facultatif sans repère ou affichage incorrect.")
        if cleanup_ids:
            check_cleanup_uses(group, cleanup_ids)
    for key, start, end, field in bounds:
        need(group_index.get(end, -1) >= start,
             f"{key} — {field} désigne un groupe absent ou antérieur ({end}).")
    for index, suggested, count in journal:
        following = groups[index + 1]["objectives"][:count] if index + 1 < len(groups) else []
        pickups = {row["questId"] for row in following if row["kind"] == "accept"}
        need(len(pickups) == count and pickups.isdisjoint(suggested),
             f"{groups[index]['id']} — le groupe suivant doit commencer par {count} prises distinctes des abandons.")
    need(prior, "Aucune étape principale.")


def lua(value):
    if isinstance(value, dict):
        return "{" + ",".join("[" + lua(k) + "]=" + lua(v) for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "{" + ",".join(map(lua, value)) + "}"
    if isinstance(value, str):
        return '"' + "".join(("\\%03d" % ord(c) if ord(c) < 32 or c in '"\\' else c) for c in value) + '"'
    if value is None:
        return "nil"
    if type(value) is bool:
        return str(value).lower()
    need(number(value) and (type(value) is not int or abs(value) <= 2**53-1), "Nombre Lua hors limites.")
    return repr(value)


def render(route):
    validate(route)
    return ("local _, ns = ...\nns.route = " + lua(route) + "\n").encode()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("route", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    with args.out.open("xb") as output:
        output.write(render(json.loads(args.route.read_bytes())))
