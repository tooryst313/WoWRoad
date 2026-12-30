# Provenance

WoWRoad réutilise le lecteur passif SillageRoute 0.2.6. Les commits d’extraction indiquent les révisions d’origine et leurs auteurs. Le code de l’addon est sous GPL-3.0-only. WoWRoad 1.5.2 conserve le suivi du journal, les conseils d’équipement et le rapport de personnage. Le lecteur signale en violet les quêtes de classe et suit la liaison du foyer, la recharge de la pierre et les vols proposés par la route. Le guidage des vols peut aussi accompagner l’approche d’un quai ou d’une entrée de donjon. Les actions de jeu restent manuelles. Le paquet sans route ne contient aucune donnée personnelle. Le dépôt fournit un exemple indépendant.

Le paquet épingle Polestar au commit `5c8ae36b4b91d464b1492b80314ba8ea98f2e59f`. Il reprend Nav, les cartes dérivées chargées à la demande, GroundSafety, des textures et les parties consultatives de Gear et Rewards. Les crédits et notices d’origine accompagnent le paquet. Les scripts de construction sélectionnent et renomment les modules et retirent les actions de jeu des modules de conseils.

Les adaptations de WoWRoad comprennent le renommage des modules, des références et des dépendances, ainsi que l’extraction des parties passives des conseils. Le script `tools/package.py` reproduit ces opérations. Les modules Nav conservent leurs licences GPL-3.0-or-later et leurs crédits. L’exception relative aux guides ne concerne pas ces modules. Les cinq textures utilisées sont celles du répertoire Media de la révision Polestar indiquée ci-dessous.

Le fichier `SOURCE.txt` indique la version du lecteur et la révision Polestar utilisée. Lors d’une construction depuis Git, le script y inscrit également la révision de WoWRoad.

[Dépôt WoWRoad](https://github.com/tooryst313/WoWRoad) · [Scripts et sources amont](https://github.com/Polestar-Guides/polestar/tree/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f) · [Notices tierces](https://github.com/Polestar-Guides/polestar/blob/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f/THIRD_PARTY.md)

Les crédits de navigation incluent Cillian Berragan et Leffe. Les cartes dérivées publiques épinglées viennent des modules Polestar Nav et portent leur licence déclarée. Les cartes brutes et données privées ne font pas partie des entrées. Les noms et marques du jeu appartiennent à leurs titulaires.

Les pondérations dérivées de wowsims dans `SpecData.lua` sont sous licence MIT. Le paquet fournit le texte et l’attribution d’origine dans `LICENSE-GEAR-DATA.txt`.

[Source Polestar épinglée](https://github.com/Polestar-Guides/polestar/tree/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f) · [Crédits Nav](https://github.com/Polestar-Guides/polestar/blob/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f/addon/Polestar_Nav/CREDITS.md)
