# Développer et publier WoWRoad

Le dossier `WoWRoad/` de ce dépôt est la source de référence du code. `main` représente la version publiée la plus récente. Les versions encore en validation terrain portent le statut de préversion sur GitHub. Développez sur une branche de ce dépôt. L’addon présent dans le projet privé WoWPex est une copie historique. L’application WoWPex publie une route en écrivant `Route.lua`. Les autres fichiers de l’addon viennent du paquet WoWRoad.

1. Travaillez sur une branche à partir de `main`. Conservez `WoWRoad/Route.lua` comme démonstration sans données de personnage.
2. Copiez le dossier candidat dans un espace de test. Dans un export de travail du dépôt privé, utilisez ce dossier à la place de `addon/WoWRoad` puis lancez `node tests/forever-addon.mjs <chemin-vers-le-JSON-Paladin-original>`. Le test publie successivement le Glas et le Paladin dans un dossier fictif et charge chaque route par le manifeste. Vérifiez aussi que la démo du ZIP démarre. Les fixtures et les résultats privés restent dans l’espace de test.
3. Relisez les fichiers, le manifeste et l’inventaire de publication. Vérifiez les notices si une dépendance est ajoutée. Construisez deux fois depuis le même commit avec la même version de Git, puis comparez les SHA‑256. Contrôlez les fichiers extraits et signez le jalon par un tag Git.
4. Après validation, faites avancer `main` vers le commit testé, puis publiez la release et son ZIP. Vérifiez les sources et le ZIP sans authentification.
5. Pour une installation autorisée, fermez WoW, sauvegardez l’addon et conservez votre route et les sauvegardes du jeu. Après la copie des fichiers, comparez les empreintes avant de relancer WoW.

## Construire le ZIP

Depuis la racine du dépôt, archivez le tag publié. Le dossier `WoWRoad/` contient les fichiers installables, y compris le `Route.lua` de démonstration. Les tests et les rapports restent hors de ce paquet.

```powershell
git -c core.autocrlf=false archive --format=zip -0 --output=WoWRoad-0.1.6.zip v0.1.6 -- LICENSE README.md CHANGELOG.md docs/utilisation.md docs/rapport-personnage.md WoWRoad
Get-FileHash WoWRoad-0.1.6.zip -Algorithm SHA256
```
