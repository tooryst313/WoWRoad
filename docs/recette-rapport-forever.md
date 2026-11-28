# Valider le rapport sur Forever

Candidat local `0.1.6-rapport-test.2`, pour Forever `1.60.1.71139`, interface `16001`. Le démoniste niveau 5 vérifie la reprise d’une route. Le chasseur niveau 32 vérifie que le rapport fonctionne aussi lorsqu’aucune route ne s’applique au personnage.

## Préparer l’essai après autorisation

1. Fermer WoW, vérifier le SHA-256 du ZIP candidat et l’extraire dans un dossier de test. Le manifeste `WoWRoad.toc` doit déclarer `WoWRoadReport` dans `SavedVariablesPerCharacter`.
2. Sauvegarder hors du dossier de jeu l’addon installé, le `Route.lua` personnel et les fichiers SavedVariables de WoWRoad avant installation. Relever leurs empreintes. Conserver la route et les sauvegardes en place lors de la mise à jour.
3. Préparer un dossier local pour les copies de contrôle. Après chaque `/reload`, déconnexion ou fermeture normale, lire le bloc `WoWRoadReport` dans `_forever_/WTF/Account/<compte>/<serveur>/<personnage>/SavedVariables/WoWRoad.lua`. Ouvrir le fichier comme texte et garder une copie par personnage et par essai.

## Démoniste niveau 5

1. Se connecter et relever l’étape, la révision et le repère de la route en cours. Vérifier que le panneau et le guidage correspondent à l’action affichée.
2. Faire progresser un objectif, si possible de zéro à un crédit, puis comparer son compteur au journal. Sur une quête prête à rendre, relever l’état au journal, faire un `/reload` et vérifier cet état dans le rapport. Effectuer ensuite le rendu. Dans le relevé suivant, vérifier que la quête a quitté le journal actif et que son rendu apparaît dans les données Blizzard.
3. En jeu, relever le niveau, l’XP actuelle et maximale, l’argent et la position. Attendre quelques secondes pour laisser les événements être traités, puis faire `/reload`. Après le rechargement, ouvrir la copie du rapport et contrôler ces données. Vérifier que le guidage reprend à l’étape attendue compte tenu des actions réalisées.
4. Se déplacer puis refermer le jeu normalement. Comparer le relevé de clôture à ce qui était visible en jeu. Vérifier que les dernières coordonnées exploitables restent associées à leur carte. Si une invocation est disponible, contrôler aussi le démon actif et ses compétences lisibles après l’avoir invoqué manuellement.

## Chasseur niveau 32

1. Se connecter sur le chasseur sans changer la route installée. Vérifier que le panneau ne reprend pas le parcours du démoniste. Relever le journal ouvert, un compteur en cours et une quête dont le rendu est connu, avec son ID si disponible. Après une nouvelle sauvegarde, chercher cet ID dans les rendus collectés. Si la liste est vide ou partielle, consigner ce que le journal et le rapport permettent de confirmer.
2. Prendre une quête dont l’abandon est acceptable, puis l’abandonner manuellement. Vérifier qu’elle sort du journal. Contrôler dans le rapport que ce retrait est distinct d’un rendu. Si l’événement reste ambigu, le rapport doit refléter cette incertitude.
3. Ouvrir manuellement un maître de vol et noter le nœud courant et quelques destinations proposées. Répéter avec un autre maître accessible. Vérifier que les destinations confirmées correspondent à celles des maîtres visités. Après reconnexion, contrôler que les observations précédentes restent présentes avec leurs dates, même sans rouvrir la fenêtre.
4. Ouvrir manuellement la fenêtre d’alchimie et relever le rang ainsi qu’une recette apprise, ses composants et leurs quantités. Attendre l’affichage de la liste, appliquer un filtre puis fermer la fenêtre. Vérifier que la vue filtrée préserve les recettes déjà observées, avec leurs dates. Si une seconde fenêtre d’artisanat est accessible, contrôler que les deux métiers restent distincts.
5. Invoquer le familier dans les conditions normales et comparer sa fiche et son grimoire au rapport après `/reload`. Le renvoyer, puis quitter le jeu normalement. Vérifier que l’absence de familier actif est représentée lorsqu’elle a pu être confirmée. Refaire à cette occasion le contrôle XP, argent et position du démoniste. Un zéro confirmé en jeu et une lecture indisponible doivent rester distincts.

## Critères d’acceptation

- Les copies portent le schéma `wowroad.character-report/1`, les bons GUID, le build et la version du candidat. Le rapport d’un personnage conserve son contenu après avoir joué l’autre.
- `capturedAt` et les dates de section situent les mesures réelles. `finalizedAt` date la clôture lors de `/reload`, d’une déconnexion ou d’une fermeture normale, si l’heure est disponible. Un relevé conservé garde la date de son observation. Une clôture peut laisser les mesures inchangées.
- Les vrais zéros et les listes vides effectivement observées restent représentables. Une lecture incomplète ou refusée reste signalée avec le statut approprié. Consigner la section, le déclencheur et ce que l’interface affichait pour chaque écart.
- Le compteur de quête, le passage à « prête à rendre », le rendu et l’abandon sont contrôlés sur des actions observables. La reprise de la route, le repère et le rapport sans route fonctionnent. Les recettes, les vols et les compétences du familier sont comparés à l’interface native dans les contextes où ils sont accessibles.

Garder les copies localement. Pour interrompre l’essai, fermer WoW, sauvegarder une copie des nouveaux rapports et restaurer l’addon précédent hors session. Une ancienne version dépourvue de déclaration `WoWRoadReport` peut cesser de conserver cette variable.

## Recette hors jeu

Depuis le dépôt WoWRoad, `node tests/regression.mjs <dossier-WoWRoad-extrait>` teste une copie du paquet dans un dossier temporaire. Sans argument, la recette lit le dossier `WoWRoad/` de la branche courante. Le dépôt WoWPex voisin fournit le simulateur et les fixtures. La variable `WOWPEX_REPO` permet d’indiquer un autre emplacement.
