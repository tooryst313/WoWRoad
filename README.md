# WoWRoad 1.3.0 pour WoW Forever

Chargez la route active, suivez les quêtes, la flèche et les cartes. Le panneau affiche les objectifs et les activités métiers. Les actions de jeu restent manuelles. Le rapport du personnage est enregistré localement, y compris sans route.

## Version 1.3.0 du 20 décembre 2026

En combat, le guidage conserve le point d’apparition déjà relié au tracé tant qu’il reste admissible. WoWRoad continue d’enregistrer les points visités pour la reprise du parcours.

La case **Dans le panneau principal** déplace les activités de métier du groupe courant entre les deux panneaux. Le suivi et les détours restent actifs. Le panneau Craft indique aussi la plus ancienne activité encore en attente et son groupe d’origine.

Quand plusieurs collectes demandent le même objet, chaque gain est compté une seule fois, dans l’ordre de la route. Une activité peut expirer dès qu’un rang de métier ou une recette observée satisfait la condition prévue. Pendant le retour au corps, le suivi conserve le dernier relevé lisible.

Les formats de route et de rapport restent `wowroad.route/1` et `wowroad.character-report/2`.

## Version 1.2.1 du 20 décembre 2026

À la déconnexion, WoWRoad privilégie la lecture finale de chaque rubrique. Si elle échoue, le rapport conserve le dernier relevé fiable de la session lorsque les événements observés le permettent. Les dates de mesure et de vérification restent distinctes. Cette protection couvre notamment le journal et ses compteurs, les compétences, les sacs, les sorts, l’équipement et l’argent. Le rapport distingue aussi la présence de la pierre de foyer de sa destination.

Les recettes apprises restent connues sans rouvrir les fenêtres de métiers. Une consultation filtrée complète le livre et conserve la date des recettes absentes de la vue. Une réponse négative explicite retire la recette concernée. L’oubli du métier invalide le livre. Les rangs et plafonds proviennent en priorité des compétences du personnage.

Le guidage conserve le tracé utilisable pendant un recalcul, y compris si le combat suspend la recherche. La minicarte et la carte du monde adoptent ensemble le trajet de remplacement. Le dessin de la minicarte et la rotation de la flèche peuvent se rafraîchir entre deux contrôles de progression.

Le rapport reste compatible avec WoWPex 1.4.0. Pour actualiser un rapport antérieur après la mise à jour, terminez une session ou rechargez l’interface.

## Version 1.2.0 du 19 décembre 2026

Le lecteur suit les groupes et les dépendances dans l’ordre prévu par la route. Le générateur choisit les quêtes, construit les boucles et regroupe les objectifs.

- Sur la **minicarte**, seule la destination active apparaît en doré. Les autres points d’apparition restent disponibles pour le calcul du trajet. Pendant une marche calculée en jeu, la flèche peut reprendre le tracé un peu plus loin si vous avez dépassé un virage. Un écart important ou persistant déclenche un nouveau calcul.
- Quand la route prévoit une **acquisition**, le lecteur la mémorise dès que les sacs ou le journal confirment la quantité demandée. Les deux compteurs ne s’additionnent pas. Si la quête n’apparaît pas au journal, le panneau peut proposer de confirmer une prise, une acquisition ou un rendu par clic droit. Seule la ligne choisie est confirmée. L’utilisation ou la remise de l’objet reste une étape distincte.
- À la **déconnexion**, si la barre d’expérience devient illisible ou revient à un niveau antérieur, WoWRoad peut reprendre ensemble le niveau, l’XP et le seuil du dernier relevé fiable de la session. Si un gain ou un changement de niveau reste à vérifier, l’XP courante reste inconnue.

Les activités de métier et les prises ou rendus facultatifs peuvent être ignorés. Une ligne de stock suit au plus un compteur natif. Si plusieurs actions consomment le même objet, le stock demandé peut réapparaître. La collecte cumulative peut manquer un objet aussitôt consommé. Les conseils de métier restent indicatifs.

Les formats restent `wowroad.route/1` et `wowroad.character-report/2`. Le dépôt contient des scénarios synthétiques et un exemple public. Les rapports du joueur restent locaux.

## Installer ou mettre à jour

Construisez le ZIP de la version 1.3.0 avec les commandes ci-dessous. Ses quatre dossiers forment un seul addon, avec les modules de navigation chargés à la demande.

1. Fermez WoW et extrayez le ZIP dans un dossier temporaire.
2. Pour mettre à jour le lecteur à route unique, **excluez le fichier `WoWRoad/Route.lua` du ZIP** lors de la copie. Le paquet construit avec `--empty` contient une route vide qui écraserait votre route active. Conservez les SavedVariables de vos personnages.
3. Copiez les quatre dossiers dans `_forever_/Interface/AddOns`. Si vous utilisiez encore la série 0.2.x, déplacez ses dossiers hors d’AddOns avant l’installation. Le lecteur ne charge plus les anciennes bibliothèques multi-routes.

Le lecteur fonctionne de manière autonome. Une route au [format documenté](contract/README.md) permet le guidage. La collecte fonctionne aussi sans route active.

## Construire

Depuis la racine du dépôt, utilisez Python 3.12 et Git. Le script assemble les fichiers du commit local `HEAD`. Préparez la révision Polestar indiquée dans un cache distinct.

```powershell
git init --bare work/polestar-cache
git -C work/polestar-cache fetch --depth 1 https://github.com/Polestar-Guides/polestar.git 5c8ae36b4b91d464b1492b80314ba8ea98f2e59f
py -3.12 -B tools/package.py --polestar work/polestar-cache --out dist/WoWRoad-1.3.0.zip --empty
```

Sans `--empty`, le script inclut la route d’exemple publique. Le fichier `WoWRoad/SOURCE.txt` du paquet indique la version et les révisions de WoWRoad et de Polestar.

Pour les contrôles généraux, les scénarios du lecteur et ceux de la collecte, installez Lupa 2.8 puis exécutez hors jeu la commande suivante.

```powershell
py -3.12 -B tests/verify_j53.py --zip dist/WoWRoad-1.3.0.zip
```

## Guidage et commandes

WoWRoad collecte automatiquement le rapport avec ou sans route active. Le jeu enregistre le rapport de chaque personnage à la déconnexion ou lors d’un `/reload`. `/wowroad` affiche le panneau. `/wowroad rapport` permet une actualisation manuelle facultative.

« Carte » ouvre la carte de la destination hors combat. Les repères W du groupe actif montrent les quêtes disponibles et leurs compteurs au survol. Le nombre indique plusieurs quêtes au même endroit. Un clic gauche sur une étape relance son guidage. Un clic droit confirme une étape manuelle. Les détours suspendent le guidage des quêtes jusqu’à la reprise.

La case **Dans le panneau principal** affiche les activités Craft du groupe courant en bleu après les objectifs de quête. Décochez-la pour les retrouver dans le panneau Craft. La case conserve son état pour le personnage et la route. Elle ne suspend ni le suivi ni le détour en cours.

Le panneau Craft indique le nombre d’activités antérieures en attente et affiche uniquement la plus ancienne encore admissible, avec son numéro de groupe. À sa réalisation ou son expiration, la suivante apparaît. Le suivi continue en arrière-plan pour toutes les activités. Un clic gauche sur une activité située lance un détour facultatif. **Reprendre** revient au guidage des quêtes. Les prolongations sur place sans destination conservent le guidage en cours.

Utilisez `/wowroad etat` et `/wowroad zone` pour contrôler le groupe, la destination et le contour. `/wowroad repartir confirmer` reprend la route active pour ce personnage en relisant les quêtes, sans effacer les autres routes ni le rapport. Les commandes de service dépendent des positions documentées par la route.

[Contrat des formats](contract/README.md) · [Sources et crédits](NOTICE.md) · [Licence](LICENSE)
