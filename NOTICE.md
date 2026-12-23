# Provenance

WoWRoad réutilise le lecteur passif SillageRoute 0.2.6. Les commits d’extraction indiquent les révisions d’origine et leurs auteurs. Le code de l’addon est sous GPL-3.0-only. La version 1.3.1 du 23 décembre 2026 est construite sans route personnelle. Le dépôt fournit un exemple indépendant.

Le paquet épingle Polestar au commit `5c8ae36b4b91d464b1492b80314ba8ea98f2e59f`. Il reprend Nav, les cartes dérivées chargées à la demande, GroundSafety, des textures et les parties consultatives de Gear et Rewards. Les crédits et notices d’origine accompagnent le paquet. Les scripts de construction sélectionnent et renomment les modules et retirent les actions de jeu des modules de conseils.

Les adaptations de WoWRoad au 19 décembre 2026 comprennent le renommage des modules, des références et des dépendances, ainsi que l’extraction des parties passives des conseils. Le script `tools/package.py` reproduit ces opérations. Les modules Nav conservent leurs licences GPL-3.0-or-later et leurs crédits. L’exception relative aux guides ne concerne pas ces modules. Les cinq textures utilisées sont celles du répertoire Media de la révision Polestar indiquée ci-dessous.

Le fichier `SOURCE.txt` du paquet indique les révisions exactes de WoWRoad et de Polestar.

[Dépôt WoWRoad](https://github.com/tooryst313/WoWRoad) · [Scripts et sources amont](https://github.com/Polestar-Guides/polestar/tree/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f) · [Notices tierces](https://github.com/Polestar-Guides/polestar/blob/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f/THIRD_PARTY.md)

Les crédits de navigation incluent Cillian Berragan et Leffe. Les cartes dérivées publiques épinglées viennent des modules Polestar Nav et portent leur licence déclarée. Les cartes brutes et données privées ne font pas partie des entrées. Les noms et marques du jeu appartiennent à leurs titulaires.

Les pondérations dérivées de wowsims dans `SpecData.lua` sont sous licence MIT. Le paquet fournit le texte et l’attribution d’origine dans `LICENSE-GEAR-DATA.txt`.

[Source Polestar épinglée](https://github.com/Polestar-Guides/polestar/tree/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f) · [Crédits Nav](https://github.com/Polestar-Guides/polestar/blob/5c8ae36b4b91d464b1492b80314ba8ea98f2e59f/addon/Polestar_Nav/CREDITS.md)
