# WoWRoad pour WoW Forever

Chargez la route active, suivez les quêtes, la flèche et les cartes. Le panneau affiche les objectifs et les activités métiers. Les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, y compris sans route.

## Construire

Python 3.12 et Git suffisent. Préparez le commit Polestar déclaré dans un cache distinct.

```powershell
git init --bare work/polestar-cache
git -C work/polestar-cache fetch --depth 1 https://github.com/Polestar-Guides/polestar.git 5c8ae36b4b91d464b1492b80314ba8ea98f2e59f
py -3.12 -B tools/package.py --polestar work/polestar-cache --out dist/WoWRoad-0.3.0-rc.1.zip
```

Le ZIP s’installe sous `_forever_/Interface/AddOns`. Ses quatre dossiers forment un seul addon, avec les modules de navigation chargés à la demande. Fermez WoW pour remplacer `WoWRoad/Route.lua`. La recette d’installation vierge peut utiliser `--empty`. Le jeu écrit les SavedVariables à la déconnexion ou au rechargement normal de l’interface. `/wowroad` affiche le panneau et `/wowroad rapport` actualise l’observation.

Le [contrat](contract/README.md) et les [crédits](NOTICE.md) accompagnent les sources.
