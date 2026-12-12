# WoWRoad 1.0.0 pour WoW Forever

Chargez la route active, suivez les quêtes, la flèche et les cartes. Le panneau affiche les objectifs et les activités métiers. Les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, y compris sans route.

## Installer ou mettre à jour

[Téléchargez le ZIP autonome](https://github.com/tooryst313/WoWRoad/releases/download/v1.0.0/WoWRoad-1.0.0.zip). Fermez le jeu et extrayez les quatre dossiers dans `_forever_/Interface/AddOns`. Pour une mise à jour du lecteur à route unique, conservez votre fichier `WoWRoad/Route.lua` et les SavedVariables. Le ZIP démarre sans route. Une installation de l’ancienne série 0.2.x doit être déplacée hors d’AddOns avant installation. Les anciennes bibliothèques multi-routes ne sont pas chargées.

Le lecteur fonctionne de manière autonome. Une route au [format documenté](contract/README.md) permet le guidage. La collecte est disponible sans route. Le [code de cette version](https://github.com/tooryst313/WoWRoad/tree/v1.0.0) et les [sources tierces](NOTICE.md) permettent de reconstruire le paquet.

## Construire

Python 3.12 et Git suffisent. Préparez le commit Polestar déclaré dans un cache distinct.

```powershell
git init --bare work/polestar-cache
git -C work/polestar-cache fetch --depth 1 https://github.com/Polestar-Guides/polestar.git 5c8ae36b4b91d464b1492b80314ba8ea98f2e59f
py -3.12 -B tools/package.py --polestar work/polestar-cache --out dist/WoWRoad-1.0.0.zip --empty
```

Le ZIP s’installe sous `_forever_/Interface/AddOns`. Ses quatre dossiers forment un seul addon, avec les modules de navigation chargés à la demande. Fermez WoW pour remplacer `WoWRoad/Route.lua`. Sans `--empty`, le script inclut la route d’exemple publique. Pour les tests hors jeu, installez Lupa 2.8 puis exécutez `py -3.12 -B tests/verify.py dist/WoWRoad-1.0.0.zip`. WoWRoad collecte automatiquement le rapport avec ou sans route active. Le jeu enregistre le rapport de chaque personnage à la déconnexion ou lors d’un `/reload`. `/wowroad` affiche le panneau. `/wowroad rapport` permet une actualisation manuelle facultative.

Le [contrat](contract/README.md) et les [crédits](NOTICE.md) accompagnent les sources.

## Guidage et commandes

« Carte » ouvre la carte de la destination hors combat. Les repères W du groupe actif montrent les quêtes disponibles et leurs compteurs au survol. Le nombre indique plusieurs quêtes au même endroit. Un clic gauche sur une étape relance son guidage. Un clic droit confirme une étape manuelle. Les détours suspendent le guidage des quêtes jusqu’à la reprise.

Utilisez `/wowroad etat` et `/wowroad zone` pour contrôler le groupe, la destination et le contour. `/wowroad repartir confirmer` reprend la route active pour ce personnage en relisant les quêtes, sans effacer les autres routes ni le rapport. Les commandes de service dépendent des positions documentées par la route.
