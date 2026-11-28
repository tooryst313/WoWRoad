# Feuille de route

## Disponible

WoWRoad lit une route Lua, suit les actions de quête et les objectifs groupés, affiche le guidage natif et les contours disponibles, et enregistre la progression par personnage et par route.

## Prévu

1. Définir et versionner le contrat JSON/Lua.
2. Mettre WoWPex en conformité avec le contrat pour l’import, l’export, la préparation des données candidates et la conversion JSON/Lua. Un assistant externe reste responsable de l’optimisation des routes.
3. Ajouter les quêtes dynamiques facultatives, de groupe, élites et de donjon. Une section dédiée permettra de les activer ou de les désactiver manuellement tout en gardant la progression et la route principale. Les quêtes de donjon utiliseront le même moteur de suivi.
4. Enregistrer les informations pertinentes du personnage et de sa progression dans les SavedVariables via les API autorisées de WoW.
5. Permettre leur import manuel dans WoWPex.
6. Valider l’ensemble avec une route de montée en niveau réelle.
