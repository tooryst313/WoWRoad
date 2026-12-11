# WoWRoad pour WoW Forever

Chargez la route active, suivez les quêtes, la flèche et les cartes. Le panneau affiche les objectifs et les activités métiers. Les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, y compris sans route.

## Construire

Python 3.12 et Git suffisent. Préparez le commit Polestar déclaré dans un cache distinct.

```powershell
git init --bare work/polestar-cache
git -C work/polestar-cache fetch --depth 1 https://github.com/Polestar-Guides/polestar.git 5c8ae36b4b91d464b1492b80314ba8ea98f2e59f
py -3.12 -B tools/package.py --polestar work/polestar-cache --out dist/WoWRoad-0.3.0-rc.5.zip
```

Le ZIP s’installe sous `_forever_/Interface/AddOns`. Ses quatre dossiers forment un seul addon, avec les modules de navigation chargés à la demande. Fermez WoW pour remplacer `WoWRoad/Route.lua`. La recette d’installation vierge peut utiliser `--empty`. WoWRoad collecte automatiquement le rapport avec ou sans route active. Le jeu enregistre le rapport de chaque personnage à la déconnexion ou lors d’un `/reload`. `/wowroad` affiche le panneau. `/wowroad rapport` permet une actualisation manuelle facultative.

Le [contrat](contract/README.md) et les [crédits](NOTICE.md) accompagnent les sources.

## Guidage et commandes

« Carte » ouvre la carte de la destination hors combat. Les repères W du groupe actif montrent les quêtes disponibles et leurs compteurs au survol. Le nombre indique plusieurs quêtes au même endroit. Un clic gauche sur une étape relance son guidage. Un clic droit confirme une étape manuelle. Les détours suspendent le guidage des quêtes jusqu’à la reprise.

Utilisez `/wowroad etat` et `/wowroad zone` pour contrôler le groupe, la destination et le contour. `/wowroad repartir confirmer` reprend la route active pour ce personnage en relisant les quêtes, sans effacer les autres routes ni le rapport. Les commandes de service dépendent des positions documentées par la route.
