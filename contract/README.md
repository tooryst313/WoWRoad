# Contrat WoWRoad

`wowroad.route/1` est une route ordonnée, identifiée par `id` et `revision`. Le JSON est la forme d’échange. `Route.lua` affecte la même table au namespace de l’addon. Le sérialiseur valide les données telles qu’elles ont été sauvegardées.

Un groupe `camp`, `sector` ou `travel` contient des objectifs bloquants, des lignes métiers distinctes et des prises facultatives. Les dépendances désignent des objectifs bloquants antérieurs. Les prises facultatives visibles et les lignes métiers ne font pas avancer le curseur principal. Un objectif natif décrit l’ID de quête et l’indice de ligne du journal à partir de 1. Une confirmation manuelle permet de conserver un repère quand cette correspondance est incertaine. Quand ce repère porte un ID de quête, le lecteur le valide aussi dès que le jeu indique que cette quête est prête à rendre ou déjà rendue.

Les points sont datés par leur provenance et exprimés en pourcentages de carte. Ils distinguent cadre Era/Forever, repère principal, alternatives, contour et spawns source. Les confirmations manuelles de quête peuvent conserver les spawns sans acquérir de faux indice natif. Les spawns peuvent rester sur une carte sans projection. Les trajets orientés se terminent au point demandé. Les services décrivent une suggestion de destination. Les stocks, compétences et recettes sont observés en jeu.

`WoWRoadCharacterReport` représente l’autre sens de l’échange, au format `wowroad.character-report/2`. Ses sections portent leurs dates et les états `ok`, `partial` ou `unavailable`. Les valeurs absentes restent inconnues. Le rapport ne dépend d’aucun groupe ou profil de route.
