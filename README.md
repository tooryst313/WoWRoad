# WoWRoad 1.5.3-rc.1 pour WoW Forever

WoWRoad guide le personnage le long d’une route produite par WoWPex. Le panneau affiche les quêtes et les métiers. La flèche et les cartes indiquent la destination. Toutes les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, même sans route.

WoWRoad affiche en violet les quêtes de classe signalées par WoWPex dans le panneau de guidage et les infobulles de la carte. Les actions ordinaires d’un groupe mixte conservent leur couleur. Sur les anciennes routes dépourvues du marqueur, l’affichage est inchangé.

## Rappels facultatifs

Ce candidat local accompagne WoWPex 1.7.1-rc.2. Le TOC annonce la prise en charge de `expireWhen.afterGroup` avec `X-Route-Expire-After-Group: 1`. Les schémas restent `wowroad.route/1` et `wowroad.character-report/2`.

Les [ramassages facultatifs](contract/README.md#ramassages-facultatifs) figurent en **bleu** dans la liste des activités du groupe courant. Un clic gauche guide vers l’objet si un repère est disponible. Un clic droit écarte la proposition. Le compteur suit les sacs. La ligne disparaît quand vous avez la quantité indiquée ou quittez le groupe. Vous pouvez ramasser un livre même si votre journal est plein. Vous restez libre de le proposer plus tard au donneur de quête.

Le lecteur annonce cette fonction avec `## X-WoWRoad-Optional-Pickups: 1` dans son TOC. Les anciennes routes conservent leurs consignes de ramassage sous forme de texte.

Le panneau principal rassemble les rappels de transport, de foyer et de service sous **Facultatif**, avec les offres de quête. Un clic gauche guide vers le repère disponible. Un clic droit retire le rappel ou écarte l’offre de quête sans la créditer. Ignorer ces lignes laisse le parcours se dérouler normalement. Quand une occasion expire, le guidage du détour associé s’arrête. Le panneau Craft conserve son suivi des métiers, y compris les collectes activées aux groupes précédents.

Les anciennes routes restent lisibles et conservent leurs rappels manuels. Une [borne de progression](contract/README.md#expiration-des-activités-craft) s’applique uniquement aux lignes qui la déclarent.

[Historique des versions](CHANGELOG.md) · [Invariants de guidage et de reprise](contract/README.md#invariants-de-guidage)

Le dépôt contient des scénarios synthétiques et un exemple public. Les rapports du joueur restent locaux.

## Pierre de foyer et maîtres de vol

Les [actions de transport](contract/README.md#transports-facultatifs) des nouvelles routes exigent le marqueur `X-WoWRoad-Transports: 1`. Le lecteur adapte les propositions au personnage sans changer le parcours. La vente, la réparation, l’apprentissage et les traversées en bateau ou en zeppelin conservent leur fonctionnement.

- **Lier la pierre.** Dans un camp de quêtes, un clic gauche sur la proposition indique l’aubergiste. Parlez-lui et choisissez la liaison dans le jeu. WoWRoad vérifie le changement de foyer. Vous pouvez changer à nouveau de foyer dans un autre camp. Si la liaison est déjà connue pour ce lieu, la ligne reste masquée.
- **Revenir au foyer.** Pour un retour prévu, WoWRoad vérifie le foyer actuel, la présence de la pierre et sa recharge. Si vous acceptez, utilisez la pierre dans vos sacs ou sur votre barre d’action. La ligne ne lance aucun sort. Si la pierre redevient disponible pendant le trajet, le lecteur peut la proposer à nouveau.
- **Découvrir une station.** À la première visite, suivez le repère du maître et ouvrez sa carte de vol. WoWRoad mémorise la station de départ et les stations que le jeu indique comme accessibles. Se tenir près du maître ne confirme aucune découverte.
- **Prendre un vol.** Entre deux stations connues, le repère vise le maître de départ. La mention « à vérifier chez le maître » indique que la desserte ou le tarif doit être confirmé, y compris pour une correspondance. Ouvrez la carte de vol. WoWRoad vérifie que la destination est accessible et que vous avez de quoi payer le billet. Sélectionnez vous-même le vol. Le guidage reprend après l’atterrissage.

Un vol peut aussi rapprocher du quai ou d’une entrée de donjon. Après l’atterrissage, le guidage reprend vers le repère prévu. Le survol du repère ne valide pas l’arrivée. Pour une traversée, le vol suivant peut apparaître une fois le personnage débarqué sur l’autre continent.

Un clic droit sur une proposition de transport enregistre un refus. **Reprendre** met fin au détour. Une action indisponible laisse le guidage terrestre en place. Le [rapport du personnage](contract/README.md#état-des-transports-au-relevé) distingue notamment une action effectuée, une proposition écartée, une indisponibilité et un vol interrompu. Aucune de ces lignes ne bloque la progression des quêtes.

## Journal de quêtes

### Nettoyage facultatif au départ

À la reprise d’un personnage, le premier groupe peut proposer des quêtes à abandonner manuellement. Vous pouvez les conserver toutes ou en retirer certaines, puis choisir **Continuer**. Ce choix est mémorisé pour le personnage et la révision de route, y compris après reconnexion ou rechargement de l’interface. Le lecteur vérifie les quêtes, leur progression et les collectes concernées avant d’afficher les propositions.

Une route qui contient ce groupe exige le marqueur `X-WoWRoad-Journal-Cleanup: 1` du TOC.

### Places nécessaires aux prochaines prises

Quand une prise exige de la place, WoWRoad relit le journal du jeu et déduit des prises à venir les quêtes déjà acceptées ou rendues. Si la place suffit, le parcours continue tout de suite. Sinon, le panneau indique combien de places manquent et affiche uniquement les quêtes prévues par WoWPex qui restent actives et inachevées, dans la limite de ce nombre. Chaque ligne donne le nom et l’identifiant de la quête.

Vérifiez la quête dans le journal du jeu avant de décider. **Un abandon fait perdre la progression de cette quête.** Vous pouvez aussi libérer de la place par un rendu. WoWRoad ne réalise aucune action de jeu. Les lignes ne sont pas cliquables et la commande `/wowroad ignorer confirmer` ne franchit pas cette étape. Le lecteur vérifie à nouveau les places disponibles après chaque changement et ne comptabilise aucun rendu pour une quête disparue.

Si le journal est incertain ou si les quêtes prévues ne suffisent plus, le guidage s’arrête sans demander d’abandon. Vérifiez le journal et, si nécessaire, actualisez le rapport pour reprendre depuis l’état réel dans WoWPex.

Le marqueur `X-WoWRoad-Abandon: 1` du TOC identifie les lecteurs compatibles avec ces groupes. Une route qui en contient exige ce marqueur. Les anciennes routes conservent leur fonctionnement.

## Conseils d’équipement

Une flèche verte signale les améliorations dans les sacs et parmi les récompenses au choix. Au rendu, le point doré indique le meilleur gain d’équipement ou, en l’absence d’amélioration, la meilleure valeur de revente de la pile. Avec le guidage actif, `/wowroad équipement` rappelle le choix conseillé.

Une pièce portée sans caractéristiques exploitables suspend uniquement les comparaisons qui en dépendent. Si l’un des choix reste incertain, WoWRoad attend avant de recommander une récompense.

## Installer ou mettre à jour

Le paquet `WoWRoad-1.5.3-rc.1.zip` contient quatre dossiers qui forment un seul addon. Les modules de navigation se chargent à la demande. Le fichier `.sha256` permet de vérifier l’intégrité du ZIP avant extraction.

1. Fermez WoW et WoWPex et extrayez le ZIP dans un dossier temporaire.
2. Pour conserver la route active lors d’une mise à jour, **excluez le fichier `WoWRoad/Route.lua` du ZIP** lors de la copie. Le paquet contient une route vide. Conservez les SavedVariables de vos personnages.
3. Fusionnez `WoWRoad`, `WoWRoad_Nav`, `WoWRoad_Nav_EK` et `WoWRoad_Nav_Kalimdor` avec leurs dossiers respectifs dans `_forever_/Interface/AddOns`. Conservez les fichiers locaux absents du paquet.
4. Vérifiez la version `1.5.3-rc.1` dans `WoWRoad/WoWRoad.toc`. Lors d’une mise à jour, vérifiez que l’empreinte de la route existante reste inchangée.

Le lecteur fonctionne de manière autonome. Une route au [format documenté](contract/README.md) permet le guidage. La collecte fonctionne aussi sans route active.

## Guidage et commandes

WoWRoad collecte automatiquement le rapport avec ou sans route active. Le jeu enregistre le rapport de chaque personnage à la déconnexion ou lors d’un `/reload`. `/wowroad` affiche le panneau. `/wowroad rapport` permet une actualisation manuelle facultative.

« Carte » ouvre la carte de la destination hors combat. Les repères W du groupe actif montrent les quêtes disponibles et leurs compteurs au survol. Le nombre indique plusieurs quêtes au même endroit. Un clic gauche sélectionne une étape ou bascule la fixation dans un secteur multi-objectifs. Un clic droit confirme une étape manuelle. Les détours suspendent le guidage des quêtes jusqu’à la reprise.

Dans un secteur, un clic gauche sur une ligne admissible fixe l’objectif si plusieurs lignes sont disponibles. Un second clic rétablit le choix automatique. En combat, le guidage garde le chemin utilisable tant que sa cible reste valide. Une visite de point ne confirme aucune quête.

La case **Dans le panneau principal** affiche les activités Craft du groupe courant en bleu après les objectifs de quête. Décochez-la pour les retrouver dans le panneau Craft. La case conserve son état pour le personnage et la route. Elle ne suspend ni le suivi ni le détour en cours.

Le panneau Craft indique le nombre d’activités antérieures en attente et affiche uniquement la plus ancienne encore admissible, avec son numéro de groupe. À sa réalisation ou son expiration, la suivante apparaît. Le suivi continue en arrière-plan pour toutes les activités. Un clic gauche sur une activité située lance un détour facultatif. **Reprendre** revient au guidage des quêtes. Les prolongations sur place sans destination conservent le guidage en cours.

Utilisez `/wowroad etat` et `/wowroad zone` pour contrôler le groupe, la destination et le nombre de positions sur la carte. `/wowroad repartir confirmer` reprend la route active pour ce personnage en relisant les quêtes, sans effacer les autres routes ni le rapport. Les commandes de service dépendent des positions documentées par la route.

## Construction et vérification locales

Le [script de construction](tools/package.py) lit la révision Git courante de WoWRoad et la révision Polestar épinglée dans la [notice](NOTICE.md). Les modifications locales absentes de la révision sont exclues. Pour créer un paquet sans parcours, utilisez `--empty`. Sans cette option, le script embarque l’exemple public ou la route passée avec `--route`. Réservez ce dernier cas à vos essais privés.

Depuis la racine du dépôt, ces commandes utilisent Python 3.12, Git, un dépôt Polestar voisin contenant la révision indiquée et Lupa 2.8 avec LuaJIT et Lua 5.1. Le fichier ZIP de sortie doit être absent. Avec Python 3.11, remplacez `-3.12` par `-3.11`.

```powershell
py -3.12 -B -X utf8 tools/package.py --polestar ..\Polestar --empty --out dist/WoWRoad-1.5.3-rc.1.zip
py -3.12 -B -X utf8 -m unittest discover -s tests
py -3.12 -B -X utf8 tests/verify_j53.py --zip dist/WoWRoad-1.5.3-rc.1.zip
```

Le [banc du lecteur](tests/verify_j53.py) vérifie le contrat, le chargement des modules, le suivi des objectifs, les rapports et la navigation. L’option `--route` ajoute le rejeu hors jeu d’un export JSON. Le [banc général](tests/verify.py) peut aussi produire un rapport synthétique avec `--report-out`. Ces contrôles utilisent un client simulé.

Les [scénarios de transport](tests/transports.lua) vérifient les changements de foyer, la recharge, les découvertes, le coût des vols, les correspondances, l’atterrissage et les interruptions. Ils contrôlent aussi les refus, la reprise à pied et les résultats enregistrés dans le rapport.

[Contrat des formats](contract/README.md) · [Sources et crédits](NOTICE.md) · [Licence](LICENSE)
