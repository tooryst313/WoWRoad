# Valider le rapport sur Forever

Le candidat local `0.1.6-rapport-test.1` reprend le suivi des routes de `v0.1.5` et ajoute le rapport automatique du personnage. Le test vise Forever `1.60.1.71139`, interface `16001`.

## Préparer l’essai après autorisation

1. Fermer WoW et vérifier le SHA-256 du ZIP. Extraire le ZIP dans un dossier de test. Confirmer que `WoWRoad.toc` déclare `WoWRoadReport` en sauvegarde par personnage.
2. Copier le dossier WoWRoad installé hors du dossier de jeu. Conserver le `Route.lua` personnel lors de la mise à jour des fichiers de l’addon. Relever son empreinte ainsi que celles des sauvegardes WoWRoad avant le premier démarrage.
3. Choisir deux personnages aux états identifiables, par exemple un personnage ayant une route en cours et un autre ayant un niveau ou un journal de quêtes différent.

## Personnage A

1. Se connecter et utiliser `/wowroad etat`. Relever la révision et l’ID actif. Confirmer que le panneau reprend normalement et que le repère correspond à l’étape.
2. Jouer une action ordinaire facile à reconnaître dans le rapport, par exemple obtenir un crédit de quête ou changer de zone. Relever un état observable du journal ou de l’inventaire.
3. Faire `/reload`, puis consulter le fichier propre à A à l’aide d’un éditeur de texte. Le chemin attendu est `_forever_/WTF/Account/<compte>/<serveur>/<personnage>/SavedVariables/WoWRoad.lua`. Lire le bloc `WoWRoadReport`. Vérifier le schéma `wowroad.character-report/1`, le GUID de A, le build, la version de l’addon, `capturedAt`, `reason = "session-end"` et les sections `identity`, `quests` et `wowroad`. Le GUID, le journal et la progression doivent correspondre à A.
4. Vérifier que l’étape et le guidage reprennent après le rechargement. Se déconnecter normalement et comparer le nouveau relevé sur disque.

## Personnage B

1. Se connecter avec un personnage différent. Comparer son état de route et son journal à ceux de A. Si possible, ouvrir manuellement une fenêtre de métier ou de vol pour observer les données réellement disponibles.
2. Quitter le jeu normalement. Lire le `WoWRoadReport` du fichier propre à B. Vérifier que le GUID et les champs lus correspondent à B et que la progression de A est absente. Le fichier de A doit conserver son dernier relevé après sa déconnexion.
3. Relever les sections `partial` ou `unavailable` ainsi que le contexte de lecture, notamment pour l’instance, les recettes, les vols et les talents. Pour un relevé conservé, vérifier que `dataCapturedAt` distingue l’ancienne lecture de la vérification récente.

Les critères d’acceptation sont l’écriture du rapport sur les trois chemins de sauvegarde, l’isolation des deux personnages et la reprise de la route. Conserver les captures de rapport localement. Si l’essai doit être interrompu, fermer WoW, conserver une copie du rapport et restaurer le dossier d’addon sauvegardé. Une version ancienne peut cesser de conserver la variable `WoWRoadReport` dans ses sauvegardes.

## Recette hors jeu

Depuis le dépôt WoWRoad, `node tests/regression.mjs <dossier-WoWRoad-extrait>` teste une copie du paquet dans un dossier temporaire. Sans argument, la recette lit le dossier `WoWRoad/` de la branche courante. Le dépôt WoWPex voisin fournit le simulateur et les fixtures. La variable `WOWPEX_REPO` permet d’indiquer un autre emplacement.
