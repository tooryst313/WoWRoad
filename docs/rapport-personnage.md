# Rapport du personnage

WoWRoad maintient un instantané par personnage, y compris en l’absence de route. Le client écrit la variable `WoWRoadReport` déclarée dans `SavedVariablesPerCharacter` lors d’un `/reload`, d’une déconnexion ou d’une fermeture normale. Le fichier se trouve dans `_forever_/WTF/Account/<compte>/<serveur>/<personnage>/SavedVariables/WoWRoad.lua`. Une fermeture forcée peut laisser la sauvegarde précédente. Le rapport contient des données personnelles de jeu et reste local. Il se lit comme des données Lua littérales.

## Dates, disponibilité et cycle

Le schéma reste `wowroad.character-report/1`. La racine contient `characterGuid`, `client` avec version, build, interface et version de l’addon, `capturedAt`, `reason` (`session` ou `session-end`) et `sections`. Le nouveau champ facultatif `finalizedAt` date la fermeture. `capturedAt` conserve la date de la dernière observation. Les dates sont en secondes Unix, quand l’heure du serveur est disponible.

Chaque section porte un `status` et peut porter un `reason`. `checkedAt` date une tentative de lecture. `dataCapturedAt` date les données utilisables dans `data`. Les quêtes, les recettes et les vols datent aussi leurs observations individuellement.

| Statut | Signification |
| --- | --- |
| `ok` | Lecture complète dans le périmètre du collecteur. Zéro, faux ou un tableau vide peuvent être des résultats observés. |
| `partial` | Données partielles ou périmètre limité. Si présent, `lastComplete` contient le précédent relevé complet sous `data` avec sa date `dataCapturedAt`. |
| `unavailable` | Lecture inexploitable. `retained = true` signale que les données précédentes sont conservées. `retainedStatus` conserve le statut de ces données lorsque disponible. `reason = "not-observed"` indique qu’aucune lecture du métier ou du vol n’a encore été effectuée. |

`PLAYER_ENTERING_WORLD` vérifie le GUID et prépare les premières lectures. Le métier et le vol attendent leur interface native. Les événements XP, niveau et argent relèvent aussitôt les valeurs utiles. Les autres événements sont regroupés sur un court délai. `PLAYER_LEAVING_WORLD` annule les lectures en attente et `PLAYER_LOGOUT` finalise l’instantané déjà collecté. [Événements du client Forever 1.60.1.71139](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemDocumentation.lua#L134-L160)

## Sections

| Section | Données et origine |
| --- | --- |
| `identity` | GUID, nom, serveur, faction, race, classe, niveau, `xp` et `xpMax` lus auprès du client. Si l’XP devient indisponible, `lastKnownXP` conserve l’ancien niveau, les valeurs et leur date. Un plafond nul exige la confirmation du niveau maximum. |
| `position` | `zone`, `uiMapId`, `x` et `y` en pourcentage via `C_Map`. Si la projection devient indisponible, `lastKnownCoordinates` garde les anciennes coordonnées avec leur carte et leur date. |
| `quests` | Journal, compteurs, quêtes prêtes à rendre, quêtes rendues et événements de quête. Le champ facultatif `activeCapacity` indique la capacité d’acceptation si `C_QuestLog.GetMaxNumQuestsCanAccept()` répond. Les sous-relevés et leurs dates sont décrits ci-dessous. |
| `professions` | `skillId`, `name`, `rank`, `maxRank` et `category` via `C_SkillInfo`, ainsi que `parentSkillLineId` et `skillLineCategoryId` quand le client les fournit. Les IDs sources permettent de regrouper les lignes liées à un même métier à l’affichage. Les catégories repliées peuvent limiter la lecture. |
| `recipes` | Observations du métier ouvert manuellement, indexées par `byProfession[professionId]`. L’observation garde le nom, les rangs, les IDs de profession de base et parente si disponibles, et un tableau `learned` dont chaque recette porte sa propre date. `legacyByProfession` conserve les anciens relevés classés par nom. |
| `flightPaths` | `byMaster[nodeId]` contient le dernier relevé daté depuis chaque maître de vol identifié. `knownByNode[nodeId]` conserve les nœuds observés comme courants ou accessibles auprès d’un maître. `lastObservation` garde la dernière vue native sans ID stable. `legacyByMap` archive les résultats cartographiques précédents, qui restent des observations non confirmées auprès d’un maître de vol. |
| `pet` | `active` indique la présence confirmée du familier actif. Les champs facultatifs `guid`, `name`, `family`, `level` et `spells` sont lus auprès du client. `spellsStatus` décrit la couverture du grimoire du familier. L’écurie et les familiers inactifs sont hors périmètre. |
| `talents`, `spells` | Spécialisation et rangs des talents actifs via les API de spécialisation et de traits. Sorts connus du joueur via la banque `Player` de `C_SpellBook`. |
| `equipment`, `bags` | Équipement porté avec emplacement et ID d’objet. Sacs du personnage avec emplacement, ID d’objet et quantité. Les liens sont facultatifs. |
| `money`, `hearthstone` | `copper` via `GetMoney`. Destination de la pierre de foyer et quantité ordinaire disponible via `GetBindLocation` et `GetItemCount`. |
| `wowroad` | `loaded`, puis `routeId`, `revision`, `activeStepId`, `displayedStepId` et `finished` pour la route principale. Les états d’étape restent `termine` et `ignore`. Ce relevé suit les actions du panneau et la progression de la route. |

### Quêtes

- `active` liste les entrées lues par `C_QuestLog.GetInfo` dans l’ordre du journal. Un objectif peut porter `index` à partir de 1, `text`, `type`, `finished`, `fulfilled` et `required`. Chaque quête peut porter `complete` et `readyForTurnIn`. `complete` garde le sens employé dans les rapports précédents. `activeTotal` et `activeVisible` permettent de repérer un journal replié ou incomplet.
- `completed` contient les IDs exposés par `GetAllCompletedQuestIDs`, triés et dédupliqués. Le collecteur effectue une seconde tentative bornée si le premier relevé de la session est vide ou inexploitable. Il relit aussi l’historique au rendu. Une liste vide qui contredit un relevé antérieur est signalée et le relevé antérieur conserve sa date.
- `activeStatus` et `completedStatus` décrivent séparément les deux listes. Leurs champs `*CapturedAt`, `*Retained` et `*Cause` indiquent la date, la rétention et la limite de lecture. `lastCompleteActive` et `lastCompleteCompleted` peuvent garder le dernier relevé complet sous `data` et `capturedAt` pendant une lecture partielle.
- `observedTurnIns[questId].at` conserve le moment d’un rendu signalé par `QUEST_TURNED_IN`, y compris juste avant la fermeture. `latestChanges[questId]` conserve jusqu’à 64 changements récents suivant `QUEST_ACCEPTED`, `QUEST_REMOVED` ou un rendu. `removedWithoutTurnIn` indique un retrait du journal avec un drapeau Blizzard négatif, compatible avec un abandon. Un retrait dont la cause reste ambiguë conserve un état distinct. [API du journal de quêtes](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/QuestLogDocumentation.lua)

### Métiers, vols et familier

- Les recettes utilisent `GetBaseProfessionInfo` ou `GetChildProfessionInfo`, puis `GetFilteredRecipeIDs` si cette lecture est accessible depuis l’addon et `GetRecipeInfo`. Une liste filtrée reste partielle et préserve les recettes apprises déjà observées. `GetRecipeSchematic` fournit les emplacements de composants. Chaque emplacement peut exposer une quantité et des options d’objets ou de monnaies. La difficulté relative et le rang où la recette devient triviale sont facultatifs. Le rang requis pour apprendre une recette reste indéterminé. [API des métiers](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua)
- Les vols sont relevés depuis la fenêtre native via `GetTaxiMapID` et `C_TaxiMap.GetAllTaxiNodes`. Les fonctions de la vue native classique servent de repli si elles sont lisibles. Dans ce cas, les noms et états restent rattachés à l’observation, sans transformer l’index du menu en identifiant. Un nœud inaccessible depuis le maître de vol consulté garde ce statut. La couverture réelle dépend des maîtres visités. [API des vols](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/TaxiMapDocumentation.lua)
- Le familier est relevé sur `UNIT_PET`, `UNIT_LEVEL` du familier et les mises à jour du grimoire ou de son interface. Le grimoire actif utilise `C_SpellBook.HasPetSpells` et la banque `Pet`. L’absence de familier confirmée par le client est distincte d’un refus d’accès. [API du grimoire](https://github.com/reckhou/WoWBlzCode/blob/1b05ef13b99e97474cab1954e97a94ea20376d6d/Forever/BlizzardInterfaceCode/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua)

La recette hors jeu simule les restrictions, les transitions et les observations successives. La disponibilité effective des APIs de métier et de vol, du journal complet du chasseur et des données du familier doit être confirmée sur Forever. [Recette sur deux personnages](recette-rapport-forever.md)
