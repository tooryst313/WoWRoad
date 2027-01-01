# Historique de WoWRoad

## Version 1.5.3-rc.1 · Candidat local

WoWRoad 1.5.3-rc.1 accompagne WoWPex 1.7.1-rc.2 pour WoW Forever.

- Les livres et autres objets à ramasser en chemin apparaissent en bleu parmi les activités facultatives du groupe. Le compteur suit la quantité en sac, même à journal plein.
- Un clic gauche active le guidage quand un repère existe. Un clic droit écarte le rappel. Aucun ramassage facultatif ne retarde le groupe ni ne valide une quête.
- Le lecteur déclare `## X-WoWRoad-Optional-Pickups: 1`. Les anciennes routes et les progressions restent compatibles.

## Version 1.5.2

WoWRoad 1.5.2 accompagne WoWPex 1.7.0 pour WoW Forever.

- Les propositions de liaison et de retour au foyer tiennent compte de l’auberge, de la présence de la pierre dans les sacs et de sa recharge.
- Le lecteur suit les stations découvertes et propose les vols entre stations connues. Chez le maître de départ, il vérifie la desserte et le prix du trajet en fonction de l’argent disponible.
- Un vol peut rapprocher le personnage d’un quai ou d’une entrée de donjon. Le lecteur attend une position sur le continent du maître avant de proposer le vol. Survoler le repère ne valide pas l’arrivée. Les traversées gardent leurs propres étapes.
- Les transports restent facultatifs et manuels. Un clic gauche guide vers le PNJ et un clic droit écarte la proposition. Le rapport distingue les actions effectuées, les refus, les indisponibilités et les vols interrompus.
- Le panneau et les infobulles de la carte affichent en violet les quêtes de classe signalées par WoWPex. Les autres quêtes gardent leur couleur, y compris dans un même groupe.
- Le marqueur `X-WoWRoad-Transports: 1` annonce la prise en charge des transports. Les formats `wowroad.route/1` et `wowroad.character-report/2` restent compatibles avec les routes et rapports antérieurs.

## Version 1.5.0

- Les conseils d’équipement restent disponibles dans les sacs et au rendu d’une quête si une pièce sans statistiques exploitables occupe un emplacement sans lien avec les objets à comparer. Un choix incertain suspend le classement des récompenses.
- Le premier groupe d’une route peut proposer un nettoyage facultatif du journal. **Continuer** conserve les quêtes restantes et mémorise le passage du groupe pour cette révision de route.
- Avant des prises exigeant de la place, le lecteur vérifie le journal et limite les abandons proposés au nombre de places manquantes. Toute action sur le journal reste manuelle.
- Les marqueurs `X-WoWRoad-Journal-Cleanup: 1` et `X-WoWRoad-Abandon: 1` indiquent la prise en charge de ces deux types d’étapes. Les formats restent `wowroad.route/1` et `wowroad.character-report/2`.

## Version 1.4.0

- Les propositions de transport, de foyer et de service peuvent rester visibles jusqu’à la fin d’un groupe. Le panneau principal les réunit avec les offres de quête sous **Facultatif**.
- Le lecteur annonce `X-Route-Expire-After-Group: 1` à WoWPex 1.6.2. Les anciennes routes `wowroad.route/1` et les rapports `wowroad.character-report/2` restent compatibles.
- La stabilisation regroupe les lectures antérieures du journal, la mémorisation de la pierre de foyer et la fermeture du guidage. Les règles de suivi et les calculs de navigation du candidat sont conservés.
- Les essais partagent la préparation des points de navigation et des routes synthétiques. Chaque scénario démarre dans un environnement Lua indépendant.

## Version 1.3.1 du 23 décembre 2026

Cette version accompagne WoWPex 1.6.0. Dans le secteur courant, le guidage peut alterner entre une collecte et un combat ou proposer deux positions successives pour la même quête. Il tient compte des passages récents, y compris devant les autres objectifs actifs.

- En **mode automatique**, le lecteur compare les positions admissibles à proximité. Un faible écart de distance ne suffit pas à changer de cible. La visite d’un point ne valide aucun objectif de quête.
- Pour **fixer un objectif** dans un secteur à plusieurs objectifs admissibles, cliquez sur sa ligne. La mention **[Fixé]** apparaît. Cliquez à nouveau pour revenir au choix automatique. La fixation cesse aussi quand la ligne est terminée ou n’est plus admissible.
- **En combat**, le lecteur conserve le chemin utilisable tant que la cible reste admissible. Un changement demandé peut donc attendre la sortie du combat.
- Dans le **panneau**, le titre suit l’action guidée. « Suite » ignore les étapes déjà accomplies. Une offre métier qui exige un rendu facultatif reste masquée tant que son préalable n’est pas confirmé.

Les formats restent `wowroad.route/1` et `wowroad.character-report/2`. Les [invariants de guidage](contract/README.md#invariants-de-guidage) détaillent le choix des points, la mémoire des visites et la reprise du tracé.

## Version 1.3.0 du 20 décembre 2026

En combat, le guidage conserve le point d’apparition déjà relié au tracé tant qu’il reste admissible. WoWRoad continue d’enregistrer les points visités pour la reprise du parcours.

La case **Dans le panneau principal** déplace les activités de métier du groupe courant entre les deux panneaux. Le suivi et les détours restent actifs. Le panneau Craft indique aussi la plus ancienne activité encore en attente et son groupe d’origine.

Quand plusieurs collectes demandent le même objet, chaque gain est compté une seule fois, dans l’ordre de la route. Une activité peut expirer dès qu’un rang de métier ou une recette observée satisfait la condition prévue. Pendant le retour au corps, le suivi conserve le dernier relevé lisible.

## Version 1.2.1 du 20 décembre 2026

À la déconnexion, WoWRoad privilégie la lecture finale de chaque rubrique. Si elle échoue, le rapport conserve le dernier relevé fiable de la session lorsque les événements observés le permettent. Les dates de mesure et de vérification restent distinctes. Cette protection couvre notamment le journal et ses compteurs, les compétences, les sacs, les sorts, l’équipement et l’argent. Le rapport distingue aussi la présence de la pierre de foyer de sa destination.

Les recettes apprises restent connues sans rouvrir les fenêtres de métiers. Une consultation filtrée complète le livre et conserve la date des recettes absentes de la vue. Une réponse négative explicite retire la recette concernée. L’oubli du métier invalide le livre. Les rangs et plafonds proviennent en priorité des compétences du personnage.

Le guidage conserve le tracé utilisable pendant un recalcul, y compris si le combat suspend la recherche. La minicarte et la carte du monde adoptent ensemble le trajet de remplacement. Le dessin de la minicarte et la rotation de la flèche peuvent se rafraîchir entre deux contrôles de progression.

## Version 1.2.0 du 19 décembre 2026

Le lecteur suit les groupes et les dépendances dans l’ordre prévu par la route. Le générateur choisit les quêtes, construit les boucles et regroupe les objectifs.

- Sur la **minicarte**, seule la destination active apparaît en doré. Les autres points d’apparition restent disponibles pour le calcul du trajet. Pendant une marche calculée en jeu, la flèche peut reprendre le tracé un peu plus loin si vous avez dépassé un virage. Un écart important ou persistant déclenche un nouveau calcul.
- Quand la route prévoit une **acquisition**, le lecteur la mémorise dès que les sacs ou le journal confirment la quantité demandée. Les deux compteurs ne s’additionnent pas. Si la quête n’apparaît pas au journal, le panneau peut proposer de confirmer une prise, une acquisition ou un rendu par clic droit. Seule la ligne choisie est confirmée. L’utilisation ou la remise de l’objet reste une étape distincte.
- À la **déconnexion**, si la barre d’expérience devient illisible ou revient à un niveau antérieur, WoWRoad peut reprendre ensemble le niveau, l’XP et le seuil du dernier relevé fiable de la session. Si un gain ou un changement de niveau reste à vérifier, l’XP courante reste inconnue.

Les activités de métier et les prises ou rendus facultatifs peuvent être ignorés. Une ligne de stock suit au plus un compteur natif. Si plusieurs actions consomment le même objet, le stock demandé peut réapparaître. La collecte cumulative peut manquer un objet aussitôt consommé. Les conseils de métier restent indicatifs.
