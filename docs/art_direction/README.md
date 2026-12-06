# Pistes de direction artistique

**Décision du producteur (2026-12-06) : piste A, clair-obscur.** Voir l'art bible dans `docs/vision.md`.

Trois pistes rendues dans Godot avec le renderer **Compatibility**, celui de la version web et téléphone.
Mêmes modèles, même caméra : seuls la palette, l'éclairage, le shading et la résolution changent.
Les modèles sont des blockouts (`tools/blender/lookdev_models.py`) : on juge l'ambiance et la lisibilité, pas le détail.

Plans, dans l'ordre de chaque planche : rue de jour, rue de nuit, silhouettes (trois survivants et le Rongeur
devant la brume de Lueur), Rongeur en gros plan.

![Comparatif](comparatif.jpg)

## A. Clair-obscur
Réaliste et désaturé, crasse procédurale sur les murs, brouillard épais. La nuit, seules les torches chaudes et le bleu
de la Lueur tranchent. Planche : [gravure.jpg](gravure.jpg).
- Pour : l'ambiance la plus sombre et la plus proche du ton visé.
- Contre : exige des assets et des textures de bien meilleure qualité pour ne pas faire « placeholder » ;
  devient boueux sur un petit écran ; on lit mal qui est qui la nuit.

## B. Conte peint
Shading toon à aplats, contours encrés, palette chaude le jour et nuit violette. Planche : [peint.jpg](peint.jpg).
- Pour : la meilleure lisibilité (silhouettes, couleurs, indices) sur téléphone ; formes simples faciles à produire
  par script et à garder cohérentes ; vieillit bien.
- Contre : en l'état trop coloré et trop « gentil » pour le ton ; il faut le noircir.

## C. Rétro basse définition
Rendu en 240x135 agrandi sans lissage, éclairage par sommet, noirs profonds. Planche : [pixel.jpg](pixel.jpg).
- Pour : le moins cher en GPU ; identité forte de jeu d'horreur indé ; masque la simplicité des modèles.
- Contre : les indices du jeu (traces, portes, visages) se lisent mal ; le style divise.

## Recommandation du studio (non retenue)
**B noirci** : garder le shading toon et les contours de B pour la lisibilité sur téléphone, mais reprendre la palette
désaturée et la nuit noire de A, avec la Lueur comme seule couleur froide et saturée. C'est le meilleur compromis
entre ton, lisibilité des indices (pilier 1) et coût de production.

## Reproduire
```
python3 tools/blender/lookdev_models.py -- game/assets
tools/run_scenario.sh game/scenarios/art_direction.json --renderer gl_compatibility
```
Les styles sont des ressources `game/art_direction/styles/*.tres` (`LookdevStyle`) : on peut en ajouter ou en régler un
sans toucher au code.
