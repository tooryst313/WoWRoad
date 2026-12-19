# WoWRoad 1.1.1 pour WoW Forever

Chargez la route active, suivez les quêtes, la flèche et les cartes. Le panneau affiche les objectifs et les activités métiers. Les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, y compris sans route.

## Correctif du 19 décembre 2026

Sur la minimap, seul le point de destination actif est marqué en doré. Le repère se déplace automatiquement quand la cible change. Tous les points d’apparition restent disponibles pour le recalcul du guidage.

Cette version réunit le lecteur J5.3 et le correctif de collecte à la déconnexion. Le lecteur suit les groupes et les dépendances dans l’ordre fourni par la route. Le générateur détermine les boucles, les quêtes à retenir et le regroupement des objectifs.

- Le guidage suit les compteurs natifs, le stock avant utilisation, les prises et rendus facultatifs ainsi que les activités de métier. Les activités facultatives peuvent être ignorées.
- La collecte sépare les valeurs courantes, les relevés partiels et le dernier état complet daté. Une mesure d’XP invalide à la sortie, notamment `0/0`, reste inconnue ou reprend une mesure datée de la même session et du même niveau.
- **Limites.** Chaque ligne de stock peut prendre en compte un seul compteur natif. Quand plusieurs utilisations consomment le même objet sur des compteurs distincts, le stock demandé peut réapparaître. Le cumul des gains entre deux relevés peut manquer un objet aussitôt consommé. Les conseils de métier restent indicatifs.

Les formats restent `wowroad.route/1` et `wowroad.character-report/2`. Le dépôt contient des scénarios synthétiques et un exemple public. Les rapports du joueur restent locaux.

## Installer ou mettre à jour

Le [ZIP stable 1.0.0](https://github.com/tooryst313/WoWRoad/releases/download/v1.0.0/WoWRoad-1.0.0.zip) reste disponible. Pour installer la version 1.1.1, construisez son ZIP avec les commandes ci-dessous. Fermez le jeu et extrayez les quatre dossiers dans `_forever_/Interface/AddOns`. Pour une mise à jour du lecteur à route unique, conservez votre fichier `WoWRoad/Route.lua` et les SavedVariables. Le ZIP démarre sans route. Une installation de l’ancienne série 0.2.x doit être déplacée hors d’AddOns avant installation. Les anciennes bibliothèques multi-routes ne sont pas chargées.

Le lecteur fonctionne de manière autonome. Une route au [format documenté](contract/README.md) permet le guidage. La collecte est disponible sans route. Le [code de cette version](https://github.com/tooryst313/WoWRoad/tree/v1.1.1) et les [sources tierces](NOTICE.md) permettent de reconstruire le paquet.

## Construire

Python 3.12 et Git suffisent. Préparez le commit Polestar déclaré dans un cache distinct.

```powershell
git init --bare work/polestar-cache
git -C work/polestar-cache fetch --depth 1 https://github.com/Polestar-Guides/polestar.git 5c8ae36b4b91d464b1492b80314ba8ea98f2e59f
py -3.12 -B tools/package.py --polestar work/polestar-cache --out dist/WoWRoad-1.1.1.zip --empty
```

Le ZIP s’installe sous `_forever_/Interface/AddOns`. Ses quatre dossiers forment un seul addon, avec les modules de navigation chargés à la demande. Fermez WoW pour remplacer `WoWRoad/Route.lua`. Sans `--empty`, le script inclut la route d’exemple publique.

Pour les contrôles généraux, les scénarios du lecteur et ceux de la collecte, installez Lupa 2.8 puis exécutez hors jeu la commande suivante.

```powershell
py -3.12 -B tests/verify_j53.py --zip dist/WoWRoad-1.1.1.zip
```

WoWRoad collecte automatiquement le rapport avec ou sans route active. Le jeu enregistre le rapport de chaque personnage à la déconnexion ou lors d’un `/reload`. `/wowroad` affiche le panneau. `/wowroad rapport` permet une actualisation manuelle facultative.

Le [contrat](contract/README.md) et les [crédits](NOTICE.md) accompagnent les sources.

## Guidage et commandes

« Carte » ouvre la carte de la destination hors combat. Les repères W du groupe actif montrent les quêtes disponibles et leurs compteurs au survol. Le nombre indique plusieurs quêtes au même endroit. Un clic gauche sur une étape relance son guidage. Un clic droit confirme une étape manuelle. Les détours suspendent le guidage des quêtes jusqu’à la reprise.

Utilisez `/wowroad etat` et `/wowroad zone` pour contrôler le groupe, la destination et le contour. `/wowroad repartir confirmer` reprend la route active pour ce personnage en relisant les quêtes, sans effacer les autres routes ni le rapport. Les commandes de service dépendent des positions documentées par la route.
