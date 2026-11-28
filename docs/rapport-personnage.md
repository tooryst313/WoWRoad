# Rapport du personnage

WoWRoad tient automatiquement un instantané après l’entrée dans le monde, y compris sans route. `WoWRoadReport` est déclaré dans `SavedVariablesPerCharacter`. Le client enregistre cette variable dans `_forever_/WTF/Account/<compte>/<serveur>/<personnage>/SavedVariables/WoWRoad.lua` lors d’une fermeture normale, d’une déconnexion ou d’un `/reload`. Le dernier passage dans `PLAYER_LOGOUT` actualise le rapport en mémoire de façon synchrone. Une fermeture forcée peut laisser le relevé précédemment écrit sur disque. [Déclaration de l’événement Forever](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemDocumentation.lua)

Le fichier peut aussi contenir d’autres variables de WoWRoad. La table `WoWRoadReport` contient des informations personnelles de jeu, dont le nom, le serveur, le GUID et l’inventaire. La récupération se fait après l’écriture du client. Un futur importeur devra traiter cette table comme des données. Le rapport reste local.

## Structure

La table racine contient `schema = "wowroad.character-report/1"`, `characterGuid`, `client` (version, build, interface, version de l’addon), `capturedAt` (secondes Unix si l’heure serveur est disponible), `reason` (`session` ou `session-end`) et `sections`. WoW conserve un instantané par personnage. Un ancien instantané portant un autre GUID est remplacé lorsque le GUID courant devient lisible.

Chaque section a un `status` et une date de vérification `checkedAt`. Les données figurent sous `data` et portent leur propre date `dataCapturedAt`. Les dates peuvent être absentes lorsque l’API ne renvoie pas l’heure.

| Statut | Signification |
| --- | --- |
| `ok` | Lecture réussie dans le périmètre du collecteur. Un tableau vide peut être un résultat observé. |
| `partial` | Certaines valeurs sont absentes ou la collecte porte sur une vue limitée, comme un métier ouvert ou une carte. |
| `unavailable` | Aucune lecture exploitable lors du dernier relevé. Si un relevé du même personnage existe, `retained = true` signale les anciennes données et `dataCapturedAt` conserve leur date. |

Les valeurs secrètes ou non sérialisables sont écartées avant de former l’instantané. Une clé absente représente une valeur inconnue. Les sacs vides, les valeurs numériques nulles et les états faux effectivement lus restent représentables.

## Sections et déclencheurs

Toutes les sections sont demandées à `PLAYER_ENTERING_WORLD`. Les événements suivants demandent ensuite les groupes utiles. Les rafales d’événements sont regroupées sur un court délai. Une sauvegarde de fin de session relit identité, position, quêtes, argent et progression ainsi que les sections encore en attente.

| Section | Champs et API | Déclencheurs et couverture |
| --- | --- | --- |
| `identity` | `guid`, `name`, `realm`, `faction`, `race`, `class`, `level`, `xp`, `xpMax`. API d’unité et `GetRealmName`. | `PLAYER_LEVEL_UP`, `PLAYER_XP_UPDATE`. La race et la classe utilisent les identifiants de l’API. |
| `position` | `zone`, `uiMapId`, `x`, `y`. `C_Map.GetBestMapForUnit`, `GetPlayerMapPosition`, `GetMapInfo` et `GetRealZoneText`. | Changement de zone, début et arrêt du mouvement. Les coordonnées en pourcentage sont omises si la projection du joueur est indisponible. |
| `quests` | `completed` contient les IDs exposés par `GetAllCompletedQuestIDs`. `active` contient `questId`, `title`, `complete` et `objectives` avec `text`, `finished`, `fulfilled`, `required` quand disponibles. Lecture par `C_QuestLog` et le lecteur partagé de WoWRoad. | Prise, retrait, rendu et mise à jour du journal. La liste des rendus est relue à l’entrée, au rendu et à la clôture. `activeStatus`, `completedStatus` et `completedCapturedAt` décrivent séparément leur couverture. |
| `professions` | Lignes `skillId`, `name`, `rank`, `maxRank`, `category` via `C_SkillInfo.GetNumSkillLines` et `GetSkillLineInfo`. | Mise à jour des compétences et ouverture d’un métier. Les catégories repliées peuvent limiter la lecture. |
| `recipes` | Dernière observation par nom de métier dans `byProfession`. Chaque observation contient `learned` et `capturedAt`. Lecture via `C_TradeSkillUI.GetRecipeInfo` et un énumérateur si disponible, avec repli sur les fonctions de l’ancienne fenêtre de métier si elles sont exposées. | Ouverture, modification ou fermeture de la vue de métier. La collecte n’ouvre pas la fenêtre. Une vue filtrée ne donne qu’une liste partielle. L’export d’API inspecté ne confirme pas la disponibilité d’un énumérateur moderne sur Forever. |
| `talents`, `spells` | Spécialisation et talents actifs via `C_SpecializationInfo`, `C_ClassTalents` et `C_Traits`. Sorts connus dans le grimoire par `C_SpellBook`, enregistrés par ID. | Changements de talents, de spécialisation ou du grimoire. La disponibilité des arbres et des rangs dépend du client et du personnage. |
| `equipment`, `bags` | Équipement par `slot` et `itemId`. Sacs par `bag`, `slot`, `itemId` et `count`. Liens d’objet si lisibles. API d’inventaire et `C_Container`. | Changement d’équipement ou `BAG_UPDATE_DELAYED`. Périmètre limité à l’équipement porté et aux sacs du personnage, y compris sac de composants si exposé. |
| `money`, `hearthstone` | `copper` via `GetMoney`. `destination` via `GetBindLocation` et quantité de pierres ordinaires dans `ordinaryCount` via `GetItemCount`. | `PLAYER_MONEY`, `HEARTHSTONE_BOUND` et mise à jour des sacs. Un lieu de foyer n’implique pas de coordonnées connues. |
| `flightPaths` | `uiMapId` de la consultation et dernières observations dans `byMap` via `C_TaxiMap.GetTaxiNodesForMap`. Seuls les nœuds explicitement découverts sont retenus. | Changement de carte, ouverture de la fenêtre des vols ou changement d’état d’un nœud. Couverture limitée aux cartes consultées. |
| `wowroad` | `loaded`, puis `routeId`, `revision`, `activeStepId`, `displayedStepId` et `finished` pour la route principale. Les états d’étape valent `termine` ou `ignore`. | Actions du panneau, changement d’étape, événements de quête et conditions du parcours. **Recommencer** actualise cette section en préservant les autres. |

La recette Lua simule les API et les événements de session. La récupération après une vraie sauvegarde, la couverture du grimoire et des arbres de talents, les recettes exposées lorsque le métier est ouvert, les vols et la disponibilité de la position en instance restent à vérifier sur Forever. [Recette sur deux personnages](recette-rapport-forever.md)
