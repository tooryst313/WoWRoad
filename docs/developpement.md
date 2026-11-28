# Développer et publier WoWRoad

Le dossier `WoWRoad/` de ce dépôt est la source de référence du code. `main` représente la dernière version stable. Développez sur une branche de ce dépôt. L’addon présent dans le projet privé WoWPex est une copie historique. L’application WoWPex publie une route en écrivant `Route.lua`. Les autres fichiers de l’addon viennent du paquet WoWRoad.

1. Travaillez sur une branche à partir de `main`. Conservez `WoWRoad/Route.lua` comme démonstration sans données de personnage.
2. Copiez le dossier candidat dans un espace de test. Dans un export de travail du dépôt privé, utilisez ce dossier à la place de `addon/WoWRoad` puis lancez `node tests/forever-addon.mjs <chemin-vers-le-JSON-Paladin-original>`. Le test publie successivement le Glas et le Paladin dans un dossier fictif et charge chaque route par le manifeste. Vérifiez aussi que la démo du ZIP démarre. Les fixtures et les résultats privés restent dans l’espace de test.
3. Relisez les fichiers, le manifeste et l’inventaire de publication. Vérifiez les notices si une dépendance est ajoutée. Construisez deux fois depuis le même commit avec la même version de Git, puis comparez les SHA‑256. Contrôlez les fichiers extraits et signez le jalon par un tag Git.
4. Après validation, faites avancer `main` vers le commit testé, puis publiez la release et son ZIP. Vérifiez les sources et le ZIP sans authentification.
5. Pour une installation autorisée, fermez WoW, sauvegardez l’addon et conservez votre route et les sauvegardes du jeu. Après la copie des fichiers, comparez les empreintes avant de relancer WoW.

## Construire le ZIP

Depuis la racine du dépôt, remplacez `v0.1.5` par le tag souhaité. Git fixe l’ordre et la date des entrées à partir du commit. L’option `-0` enregistre les fichiers sans compression et la configuration ci-dessous conserve les fins de ligne LF. La liste explicite correspond à la distribution 0.1.5.

```powershell
git -c core.autocrlf=false archive --format=zip -0 --output=WoWRoad-0.1.5.zip v0.1.5 -- LICENSE README.md CHANGELOG.md ROADMAP.md docs/utilisation.md docs/developpement.md WoWRoad/Game.lua WoWRoad/Groups.lua WoWRoad/Navigation.lua WoWRoad/Progress.lua WoWRoad/Route.lua WoWRoad/RouteRules.lua WoWRoad/SearchArea.lua WoWRoad/WoWRoad.lua WoWRoad/WoWRoad.toc
Get-FileHash WoWRoad-0.1.5.zip -Algorithm SHA256
```

Le tag public 0.1.5 reprend les sept modules Lua de l’installation locale validée sous le numéro 0.1.4. Les différences attendues sont la ligne de version du manifeste et la route de démonstration publique.
