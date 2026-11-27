# WoWRoad

WoWRoad est un essai de guide de route perso pour WoW Forever. Il lit une route Lua et guide le joueur étape par étape. Il s’appuie sur le journal de quêtes et les repères du jeu pour guider le joueur.

Version expérimentale, à utiliser à vos risques et périls. Le projet est indépendant de Blizzard. Usage personnel gratuit. Toute commercialisation nécessite un accord écrit préalable. Voir [LICENSE](LICENSE).

**Build de référence** — WoW Forever `1.60.1.71139`, interface `16001`. Les tests sous Lua 5.1 avec des API simulées ont réussi. L’essai en jeu reste à faire.

Copiez le dossier `WoWRoad` dans `_forever_/Interface/AddOns/`, puis activez l’addon. Pour utiliser votre itinéraire, remplacez le fichier `WoWRoad/Route.lua` de démonstration par votre propre `Route.lua` définissant `WoWPexRoute`, puis rechargez l’interface.

[Code source de l’addon](WoWRoad/)
