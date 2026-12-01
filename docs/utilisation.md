# Utiliser WoWRoad

Le panneau indique l’action à faire et le point de destination quand la route en fournit un. Le bouton **Carte** ouvre la carte de destination. **Rétablir le guidage** relance le suivi du repère de l’étape ou de la quête lorsque le client le permet. Un repère personnel garde la priorité.

Les groupes affichent ensemble les compteurs du journal Blizzard. Lorsque le dernier objectif d’un groupe possède son propre point ou contour, WoWRoad peut basculer vers celui-ci. Les contours s’affichent sur la mini-carte lorsque la position et la carte sont disponibles. Les prises, objectifs et rendus suivent l’état du journal. **Terminé** sert aux trajets à confirmation manuelle.

- `/wowroad` affiche ou masque le panneau.
- `/wowroad etat` affiche le build du client, la révision et l’étape ainsi que la destination, le repère relu et l’état des API de carte et de suivi.
- `/wowroad zone` indique l’état du contour.
- **Recommencer** ou `/wowroad repartir confirmer` réinitialise la progression de la route actuelle pour le personnage connecté. Le journal permet de retrouver les quêtes déjà rendues.

Le menu **Routes** permet de choisir une autre route chargée par le jeu. Le choix et l’avancement sont enregistrés pour le personnage. Si la révision change, WoWRoad repart du début de cette route et valide à nouveau les étapes avec le journal. Préservez le dossier `Routes/` et l’index `Routes.xml` lors des mises à jour. Pour migrer une installation antérieure, sauvegardez son `Route.lua` personnel et republiez, WoW fermé, le même JSON avec le même identifiant et la même révision. Le schéma actuellement lu est `wowpex.route/1`.
