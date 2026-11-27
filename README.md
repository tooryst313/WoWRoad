# WoWRoad

WoWRoad est un essai de guide de route perso pour WoW Forever. Il lit une route Lua et guide le joueur étape par étape. Il s’appuie sur le journal de quêtes et les repères du jeu. Les routes peuvent grouper des objectifs et tracer leurs zones de recherche sur la mini-carte.

Version expérimentale, à utiliser à vos risques et périls. Le projet est indépendant de Blizzard. Usage personnel gratuit. Toute commercialisation nécessite un accord écrit préalable. Voir [LICENSE](LICENSE).

**Build de référence** — WoW Forever `1.60.1.71139`, interface `16001`. Le groupe du Glas a été essayé en jeu sur la préversion 0.1.3-test.1. Le parcours normal, de la prise des quêtes au rendu, a été testé hors jeu sous Lua 5.1 avec des API simulées.

Copiez le dossier `WoWRoad` dans `_forever_/Interface/AddOns/`, puis activez l’addon. Pour utiliser votre itinéraire, remplacez le fichier `WoWRoad/Route.lua` de démonstration par votre propre `Route.lua` définissant `WoWPexRoute`, puis rechargez l’interface.

[Code source de l’addon](WoWRoad/)
