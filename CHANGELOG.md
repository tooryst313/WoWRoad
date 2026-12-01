# Historique des versions

## 0.2.0

- Charge les routes de l’index `Routes.xml` et permet de les sélectionner depuis le panneau.
- Retient la dernière route par personnage. Une nouvelle révision reprend du début et relit le journal, tandis que les autres progressions restent disponibles.

## 0.1.8

- Associe un libellé divergent à sa ligne native lorsque les autres objectifs de la quête et le type de la ligne lèvent l’ambiguïté. Les groupes peuvent avancer dès que leurs lignes sont terminées, y compris si un autre objectif de la quête est prévu à une étape ultérieure.

## 0.1.7

- Utilise le suivi Blizzard pour les objectifs actifs dont la route ne connaît pas les coordonnées.
- Affiche les lignes natives des objectifs regroupés au même point, y compris si leurs libellés de catalogue sont identiques.
- Ajoute au rapport la capacité du journal lorsque le client la fournit.

## 0.1.6

- Enregistre un rapport local par personnage, avec provenance et état de lecture du journal.
- Affiche les compteurs natifs et les objectifs terminés dans les groupes. Les compteurs restent liés aux données lues dans le journal.
- Permet de rétablir le guidage sans changer l’étape. Après un changement de carte, privilégie un repère de quête utilisable et reprend le guidage dès que le client le permet.
- Conserve les formats existants et la progression par personnage et par route.

## 0.1.5

- Consolide le guidage validé sur Forever avec la version locale 0.1.4. Les sept modules Lua du paquet reprennent ceux validés en jeu.
- Le repère suit les transitions entre prises, objectifs, groupes et rendus. La reprise rouvre l’objectif ou le groupe lorsque le journal confirme qu’un objectif reste à faire.
- **Terminé** est réservé aux trajets à confirmation manuelle. Le dernier repère est retiré en fin de route avec un nombre borné de vérifications périodiques.
- Ajoute une procédure de construction vérifiable et de mise à jour.

## 0.1.4

- Progression isolée par personnage et par route. Ajout de la reprise des anciennes sauvegardes et de la réinitialisation de route.

## 0.1.3

- Groupes d’objectifs, compteurs en parallèle, contours de recherche et guidage vers le dernier objectif restant.

Les [releases précédentes](https://github.com/tooryst313/WoWRoad/releases) conservent les notes et les paquets historiques.
