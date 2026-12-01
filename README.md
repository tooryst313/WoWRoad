# WoWRoad

WoWRoad est un essai de guide de route perso pour WoW Forever. Il lit une route Lua et guide le joueur étape par étape. Il s’appuie sur le journal de quêtes et les repères du jeu. Les routes peuvent grouper des objectifs et tracer leurs zones de recherche sur la mini-carte.

Version expérimentale, à utiliser à vos risques et périls. Le projet est indépendant de Blizzard. Usage personnel gratuit. Toute commercialisation nécessite un accord écrit préalable. Voir [LICENSE](LICENSE).

**Build de référence** — WoW Forever `1.60.1.71139`, interface `16001`. La version 0.2.0 lit les routes `wowpex.route/1` de WoWPex 0.4.0 et enregistre localement les rapports `wowroad.character-report/1`. Le guidage et les compteurs ont été vérifiés en simulation Lua 5.1. Le guidage en grotte reste à valider en jeu.

## Installer et utiliser

Fermez WoW, puis copiez le dossier `WoWRoad` du ZIP dans `_forever_/Interface/AddOns/`. Pour une mise à jour, sauvegardez le dossier WoWRoad. Préservez l’index `Routes.xml` et le dossier `Routes/` déjà publiés lorsque vous remplacez les fichiers de l’addon. Les sauvegardes de progression sont gérées par WoW dans `WTF`.

Activez l’addon puis utilisez `/wowroad` pour afficher le panneau. Publiez vos routes depuis WoWPex, WoW fermé. Au démarrage, le jeu charge les fichiers déclarés dans `Routes.xml`. Ouvrez **Routes** dans le panneau pour choisir un itinéraire. Le journal valide les actions et WoWRoad reprend par personnage et par route.

[Aide](docs/utilisation.md) · [Développement et publication](docs/developpement.md) · [Historique des versions](CHANGELOG.md) · [Feuille de route](ROADMAP.md) · [Code de l’addon](WoWRoad/)
