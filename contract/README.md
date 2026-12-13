# Contrat WoWRoad

`wowroad.route/1` est une route ordonnée, identifiée par `id` et `revision`. Le JSON est la forme d’échange. `Route.lua` affecte la même table au namespace de l’addon. Le sérialiseur valide les données telles qu’elles ont été sauvegardées.

Un groupe `camp`, `sector` ou `travel` contient des objectifs bloquants, des lignes métiers distinctes et des prises facultatives. Un camp de passage peut contenir uniquement des prises facultatives au point du camp. Le curseur le franchit sans arrêt et ses prises restent visibles à proximité pendant le trajet qui suit. Une dépendance principale désigne une action bloquante antérieure. Une prise facultative peut aussi dépendre d’une autre prise facultative antérieure. Les prises facultatives visibles et les lignes métiers ne font pas avancer le curseur principal. Un objectif natif décrit l’ID de quête et l’indice de ligne du journal à partir de 1. Une confirmation manuelle permet de conserver un repère quand cette correspondance est incertaine. Quand ce repère porte un ID de quête, le lecteur le valide aussi dès que le jeu indique que cette quête est prête à rendre ou déjà rendue.

Les points sont datés par leur provenance et exprimés en pourcentages de carte. Ils distinguent cadre Era/Forever, repère principal, alternatives, contour et spawns source. Les confirmations manuelles de quête peuvent conserver les spawns sans acquérir de faux indice natif. Les spawns peuvent rester sur une carte sans projection. Les trajets orientés se terminent au point demandé. Les services décrivent une suggestion de destination. Les stocks, compétences et recettes sont observés en jeu.

`WoWRoadCharacterReport` représente l’autre sens de l’échange, au format `wowroad.character-report/2`. Ses sections portent leurs dates et les états `ok`, `partial` ou `unavailable`. Les valeurs absentes restent inconnues. Le rapport ne dépend d’aucun groupe ou profil de route.

## Extensions compatibles de J5.3

Les champs supplémentaires conservent les formes d’action de la V1. Pour une nouvelle étape principale observée, la V1 garde son geste de confirmation sur la ligne `manual`. L’offre distante, le rendu conditionnel et les preuves de métier restent facultatifs. Ils n’apparaissent jamais dans les dépendances principales.

| Ligne | Données et comportement |
|---|---|
| `objective` | `questId` et `index` désignent une seule ligne native. Un `quantity` documentaire sert de dénominateur de secours. La valeur courante reste inconnue si le journal ne la fournit pas. |
| `manual` principal, `watch = bag` | `questId`, `item` et `quantity` entiers positifs. Le stock, la quête prête ou rendue et, avec `index`, la ligne déjà achevée suffisent. Pour une conversion unitaire documentée, `includeCredit = true` additionne le crédit partiel et le stock si le total natif concorde. |
| `optionalAccepts` | `showInGroup = true` sur une prise avec point étend sa visibilité au groupe courant, sous réserve du niveau, des dépendances et d’une place au journal lorsque la capacité est connue. Ailleurs la proximité s’applique. |
| `optionalTurnins` | Liste de `turnin` avec point, affichés dans le groupe courant pour les quêtes actives ou prêtes et non rendues. Une prise facultative antérieure peut figurer dans `requires`. |
| Craft, `item` | La réserve mesure le stock actuel. Pour `tracking = collect`, le cumul commence au premier relevé après activation et additionne les écarts positifs entre deux observations valides. Une interruption change la référence sans ajouter de gains. Pour `tracking = acquire`, le premier stock suffisant reste mémorisé. |
| Craft, `manual`, `watch = budget` | `item`, `quantity` et `unitPrice` en cuivres pour le calcul du solde manquant, sans point. La monnaie valide le budget. La possession du stock complet clôt le rappel. |
| Craft, `manual`, `watch = recipe` | `recipe` désigne la recette à connaître. `skill` et `minSkill` peuvent préciser le seuil. |
| Craft, `manual`, `watch = accept`, `credit` ou `turnin` | `questId` requis. Une offre peut préciser `minLevel`, `skill` avec `minSkill`, une recette déjà connue qui exclut l’offre et les dépendances principales. Le crédit suit le seuil de compétence, une ligne native ou l’état de quête. Le rendu attend la prise effective et le journal. |
| Craft, `product` | La première possession de la quantité demandée est mémorisée. Les matériaux et la recette donnent des indications de faisabilité. |

Pour le rapport `wowroad.character-report/2`, un relevé contradictoire à la fermeture rend la section indisponible. Le dernier relevé complet reste daté dans `lastComplete.dataCapturedAt` et séparé dans `lastComplete.data`. Le journal distingue les ID encore lisibles, les objectifs partiels, `lastCompleteActive`, `lastCompleteCompleted` et les événements de rendu. L’XP peut reprendre la dernière mesure datée du même niveau et de la même session sous statut partiel. Une lecture de sortie à `0/0` ne prouve aucune perte d’XP.

Le cumul observe les variations nettes des sacs, toutes origines confondues. Il peut manquer un gain immédiatement consommé. Ni l’achat ni la fabrication ne sont attestés par la seule présence de l’objet.
