# Contrat WoWRoad

`wowroad.route/1` est une route ordonnée, identifiée par `id` et `revision`. Le JSON est la forme d’échange. `Route.lua` affecte la même table au namespace de l’addon. Le sérialiseur valide les données telles qu’elles ont été sauvegardées.

Un groupe `camp`, `sector` ou `travel` contient des objectifs bloquants, des lignes métiers distinctes et des prises facultatives. Un camp de passage peut contenir uniquement des prises facultatives au point du camp. Le curseur le franchit sans arrêt et ses prises restent visibles à proximité pendant le trajet qui suit. Une dépendance principale désigne une action bloquante antérieure. Une prise facultative peut aussi dépendre d’une autre prise facultative antérieure. Les prises facultatives visibles et les lignes métiers ne font pas avancer le curseur principal. Un objectif natif décrit l’ID de quête et l’indice de ligne du journal à partir de 1. Une confirmation manuelle permet de conserver un repère quand cette correspondance est incertaine. Quand ce repère porte un ID de quête, le lecteur le valide aussi dès que le jeu indique que cette quête est prête à rendre ou déjà rendue.

Chaque position indique sa provenance et ses coordonnées en pourcentages de carte. Le cadre `era` ou `forever` détermine la projection. Le repère principal `point` fixe la destination de départ. Le lecteur utilise les positions sources `spawns` et les `alternatives` compatibles pour le guidage local. Une position sans projection reste documentée. Une confirmation manuelle de quête peut conserver les apparitions sans recevoir d’indice natif.

Le validateur refuse les surfaces d’objectif dessinées. Le jeu gère ses propres zones natives. Les sentiers orientés `path` restent réservés aux arrivées et se terminent au repère demandé. Les services décrivent une suggestion de destination. Les stocks, compétences et recettes sont observés en jeu.

`WoWRoadCharacterReport` représente l’autre sens de l’échange, au format `wowroad.character-report/2`. Ses sections portent leurs dates et les états `ok`, `partial` ou `unavailable`. Les valeurs absentes restent inconnues. Le rapport ne dépend d’aucun groupe ou profil de route.

## Invariants de guidage

WoWRoad 1.3.1 suit les groupes de WoWPex 1.6.0 dans l’ordre prévu. Les choix locaux ne modifient ni la route ni ses dépendances. Les actions de jeu restent manuelles.

### Dans le secteur courant

- `Groupes.lua` confronte les lignes du groupe au journal. Le choix automatique porte sur les objectifs natifs actifs, déverrouillés et inachevés qui disposent d’un point et dont la quête reste à faire. Les sources admissibles sont `Npc`, `Item`, `Object` et les objectifs sans type de source explicite. Les déclencheurs, les étapes manuelles, les offres facultatives et les détours gardent leur propre guidage.
- `Waypoints.lua` projette le point principal, les apparitions et les alternatives de sa carte. Une position physique en double ne compte qu’une fois par ligne. Le continent, la carte, la phase explicite, l’altitude et les restrictions en intérieur conditionnent le choix local. Une phase inconnue ne confirme aucune phase exigée. Les positions documentent des possibilités, sans garantir la présence effective d’une cible.
- Le lecteur compare ensemble les points admissibles des lignes en concurrence. Il privilégie le point le plus proche hors du rayon immédiat sans visite récente, puis la visite la plus ancienne hors du rayon, puis un point dans le rayon. À priorité égale, il conserve la cible si le gain ne dépasse pas le plus petit de deux seuils, 4 yards ou 10 % de la distance courante.
- Un clic gauche sur une ligne admissible parmi plusieurs limite le choix à cette ligne. Un autre clic sur la même ligne libère le choix. Le changement de groupe, la fin de la ligne ou la perte de son admissibilité lèvent la fixation.

### Visites et progression

L’entrée dans un rayon de 12 yards marque la visite, avec un écart vertical strictement inférieur à 8 yards si l’altitude est précisée. La mémoire reste propre à chaque ligne du groupe courant pendant cinq minutes. Elle continue à observer les autres lignes actives pendant une fixation ou un combat. Elle disparaît au changement de groupe ou au rechargement de l’interface.

Un refus du moteur écarte la même position physique pendant 20 secondes pour toutes les lignes du groupe, à altitude et phase identiques. Les autres points restent disponibles. La visite, le refus et le changement de cible n’accordent aucun crédit de quête. Les preuves viennent des observations du journal, des sacs et des confirmations prévues par le contrat. Une arrivée de trajet conserve son contrôle de proximité.

### Continuité du tracé

`Navigation.lua`, `Interface.lua` et `WorldQuests.lua` associent la destination à sa ligne. Le panneau, la flèche, la minicarte et la carte du monde suivent ce même choix. Un seul point est envoyé au moteur. Sans tracé confirmé, une direction estimée reste possible vers un repère connu. Le lecteur ne dessine aucun segment artificiel entre apparitions.

Le guidage conserve le chemin utilisable pendant un recalcul et, en combat, le point déjà relié tant qu’il reste admissible. Une demande manuelle peut attendre la reprise. Un changement réel de cible invalide les réponses en retard. Le rafraîchissement visuel de la flèche et des cartes ne valide aucune action et ne déclenche aucune recherche.

Les protections ciblées de [secteur.lua](../tests/secteur.lua) couvrent le changement de ligne, la stabilité, les dépendances, les visites pendant la fixation et le combat, ainsi que le refus partagé. [client.lua](../tests/client.lua) couvre notamment le cas d’un objectif unique et la reprise après une interruption.

## Suivi des actions de route

Quand `instructionQuests` est présent, chaque ligne de consigne est associée à un identifiant de quête. Le titre suit l’action guidée et les consignes déjà satisfaites disparaissent. L’aperçu « Suite » reste sans effet sur la progression.

La ligne `manual` permet de confirmer une étape principale. L’offre distante, le rendu conditionnel et les preuves de métier restent facultatifs. Ils n’apparaissent jamais dans les dépendances principales.

| Ligne | Données et comportement |
|---|---|
| `objective` | `questId` et `index` désignent une seule ligne native. Le champ `quantity` sert de dénominateur de secours. Sans suivi d’acquisition, la valeur courante reste inconnue si le journal ne la fournit pas. |
| `objective` avec `acquisition = true` | `item` et `quantity` sont des entiers positifs. Le lecteur mémorise l’acquisition par action lorsque les sacs ou le journal confirment la quantité. Les deux compteurs ne s’additionnent pas. |
| `manual` principal, `watch = bag` | `questId`, `item` et `quantity` entiers positifs. Le stock, la quête prête ou rendue et, avec `index`, la ligne déjà achevée suffisent. Pour une conversion unitaire documentée, `includeCredit = true` additionne le crédit partiel et le stock si le total natif concorde. |
| `optionalAccepts` | `showInGroup = true` sur une prise avec point étend sa visibilité au groupe courant, sous réserve du niveau, des dépendances et d’une place au journal lorsque la capacité est connue. Ailleurs la proximité s’applique. |
| `optionalTurnins` | Liste de `turnin` avec point, affichés dans le groupe courant pour les quêtes actives ou prêtes et non rendues. Une prise facultative antérieure peut figurer dans `requires`. |
| Craft, `item` | Sans `tracking`, chaque ligne lit le stock actuel. Avec `tracking = collect`, les gains observés sont répartis entre les collectes admissibles. Avec `tracking = acquire`, le premier stock suffisant reste mémorisé. |
| Craft, `manual`, `watch = budget` | `item`, `quantity` et `unitPrice` en cuivres pour le calcul du solde manquant, sans point. La monnaie valide le budget. La possession du stock complet clôt le rappel. |
| Craft, `manual`, `watch = recipe` | `recipe` désigne la recette à connaître. `skill` et `minSkill` peuvent préciser le seuil. |
| Craft, `manual`, `watch = accept`, `credit` ou `turnin` | `questId` requis. Une offre peut préciser `minLevel`, `skill` avec `minSkill`, une recette déjà connue qui exclut l’offre et les dépendances principales. Une offre `accept` peut aussi dépendre d’un rendu Craft antérieur. Le crédit suit le seuil de compétence, une ligne native ou l’état de quête. Le rendu attend la prise effective et le journal. |
| Craft, `product` | La première possession de la quantité demandée est mémorisée. Les matériaux et la recette donnent des indications de faisabilité. |

Le contrat vérifie aussi le maître de repli (`fallbackFor`), la recette associée à un achat de patron (`forRecipe`) et l’outil d’une collecte (`tool`). Pour un livre obtenu en récompense, `rewardAction` et `rewardQuestId` lient l’acquisition au rendu du même groupe. Un seul choix est permis par rendu. La lecture du livre doit référencer le même objet et le même rendu.

### Acquisitions directes

Le lecteur peut mémoriser l’acquisition dès le groupe de prise, lorsque la quête est active ou après confirmation de la prise requise. L’objet peut donc être acquis avant la visite prévue. Un désaccord entre la quantité du journal et celle de la route appelle une vérification tant que la ligne ou la quête n’est pas achevée. Une acquisition mémorisée reste valable après disparition de l’objet. Elle ne confirme ni la prise de quête, ni l’utilisation de l’objet, ni le rendu. Le lecteur respecte les dépendances de l’action.

Si le journal ne permet pas de trancher, un clic droit sur une ligne principale déverrouillée qui propose la confirmation valide cette seule action. Le lecteur ne crée aucune entrée dans l’historique des quêtes rendues. Les routes sans `acquisition = true` conservent leur mode de suivi.

### Stocks et collecte cumulative

Le stock `watch = bag` s’appuie sur un seul `index` natif éventuel. Le champ `indices` peut documenter plusieurs consommations, avec un indice distinct par unité. Il exclut `index` et `includeCredit`. Le lecteur ne cumule pas les crédits de plusieurs lignes pour un même stock. La collecte cumulative des métiers observe les variations nettes des sacs, toutes origines confondues. Elle peut manquer un gain immédiatement consommé. Ni l’achat ni la fabrication ne sont attestés par la seule présence de l’objet.

Pour un même objet, chaque hausse nette est attribuée une seule fois, dans l’ordre des groupes puis des lignes `collect` déjà actives, admissibles et incomplètes. Chacune reçoit au plus son manque. Un surplus ne se reporte pas sur une collecte future. À l’activation, à la reconnexion ou après une mesure indisponible, le premier relevé valide fixe la référence sans gain rétroactif. Une baisse du stock laisse les cumuls acquis.

### Expiration des activités Craft

Seules les lignes `craft` peuvent porter une condition facultative `expireWhen`. WoWPex choisit une des deux formes avec des entiers strictement positifs.

| Condition | Expiration |
|---|---|
| `{"skill":165,"minSkill":10}` | Le rang observé en Travail du cuir atteint ou dépasse 10. |
| `{"recipe":2152}` | La recette 2152 est connue. |

Une mesure inconnue ou un changement de groupe ne suffit pas à faire expirer une ligne. Pour un besoin partagé, la condition doit rendre l’ensemble de la demande inutile. À défaut, WoWPex omet le champ.

WoWRoad mémorise l’expiration dans la progression du personnage, même si la preuve précède le groupe concerné. Une réussite déjà mémorisée reste acquise. Les activités expirées quittent le suivi visible et le guidage avant la répartition des gains, sans valider l’objectif ni redistribuer les crédits passés. La route d’origine reste intacte. Une reprise à zéro de la route efface aussi les expirations.

## Rapport de personnage

Dans `wowroad.character-report/2`, le dernier relevé complet reste daté dans `lastComplete.dataCapturedAt` et séparé dans `lastComplete.data`. Le journal distingue les ID encore lisibles, les objectifs partiels, `lastCompleteActive`, `lastCompleteCompleted` et les événements de rendu.

### Fraîcheur à la fermeture

Chaque rubrique distingue la vérification (`checkedAt`) de la mesure (`dataCapturedAt`). `finalizedAt` date la fermeture du rapport. `captureEvent` identifie son déclencheur. La validité dépend de la couverture et des changements observés depuis la mesure, sans seuil d’âge arbitraire.

| État | Usage |
|---|---|
| `ok`, source `direct` | La lecture complète et cohérente prime. Les contrôles de sortie écartent les faux zéros et les listes amputées. |
| `ok`, source `session-snapshot` | La lecture de sortie a échoué. Les valeurs et la date proviennent du dernier relevé complet du même personnage depuis le dernier `PLAYER_LOGIN`. `readStatus` et, s’il existe, `readReason` décrivent la tentative de sortie. |
| `partial` | Seules les informations effectivement couvertes sont utilisables. Une liste partielle ne suffit pas à exclure un apprentissage. |
| `retained`, `lastComplete` isolé ou `legacyByProfession` | Archive datée. Une ancienne observation ne devient pas une preuve de session au rechargement. |
| `unavailable` | Pas de mesure courante fiable. `fallbackBlocked = unresolved-change` indique un changement non résolu. |

Une demande de déconnexion ou de fermeture déclenche au plus une capture anticipée. Une annulation maintient le suivi des événements. Les changements de sacs, d’argent et de compétences font déjà l’objet d’une lecture immédiate. Un événement non résolu invalide le secours concerné jusqu’à une nouvelle lecture complète. Aucun relevé périodique au repos.

Pour les quêtes, consulter séparément `activeSource`, `activeCapturedAt`, `activeReadStatus`, `activeCause` et leurs équivalents `completed*`. Les objectifs peuvent être repris ensemble si aucune ligne lisible, aucun changement non résolu et aucun écart d’effectif ne contredit le relevé. Les rendus observés gardent leur propre date.

Les livres de recettes restent partiels. Avec `knowledgeVersion = 1`, `byProfession` réunit les apprentissages observés pour ce personnage, y compris lors de sessions précédentes. La liste `learned` du sommet reprend le dernier livre. Chaque recette garde son `capturedAt` et ses composants leur `reagentsCapturedAt`. Les rangs valides des compétences sont prioritaires, avec `rankSource` et `rankCapturedAt`. Un plafond nul dans un livre ne prouve aucun rang.

La source `known-recipes` indique une reprise sans consultation pendant cette session. Les livres et lignes hérités portent `previousSession = true`. Une consultation partielle actualise seulement les lignes lues. Une réponse explicite `learned = false` retire la recette, y compris sous la clé du métier parent ou enfant. Une ligne absente ou illisible ne change rien.

Un changement de métier non résolu à la sortie suspend les connaissances concernées dans `pendingByProfession` jusqu’à une lecture complète. La disparition du métier ou une régression confirmée du rang ou du plafond entre mesures de compétences cohérentes écarte le livre dans `legacyByProfession`. Un réapprentissage ne réactive pas ces archives. Pour la transition depuis J6.5, seules les recettes datées de la dernière consultation d’un livre archivé à la reconnexion sont reprises après vérification du métier et des rangs dans les deux rapports. Les autres archives restent exclues.

La quantité de pierres de foyer peut provenir des sacs déjà parcourus. `countSource`, `countCapturedAt`, `bindSource` et `bindCapturedAt` séparent la possession de la destination.

### Expérience

Une lecture de sortie à `0/0` ne prouve aucune perte d’XP. Si la mesure est invalide, `identity.data.lastKnownXP` peut conserver la dernière mesure datée de la session. Le lecteur peut reprendre ensemble `level`, `xp` et `xpMax` sous statut `partial` au même niveau, ou à la fermeture si le niveau lu régresse ou manque au relevé final. Dans ce cas, `identity.dataCapturedAt` conserve la date de la mesure. Un niveau supérieur ou un gain non résolu empêche cette reprise. La mesure antérieure ne devient pas l’XP courante du nouveau niveau.
