# Concept art, direction A (clair-obscur)

Premières planches dans la direction choisie par le producteur (voir l'art bible de `docs/vision.md`).
Rendus Blender Cycles avec brume volumétrique, à partir de formes simples générées par script :
on juge la composition, la lumière, les silhouettes et l'ambiance, pas le détail des modèles.
Ce ne sont pas des captures du jeu : le rendu web sera plus simple (brouillard de distance, pas de volumétrie).

- `planche_lieux.jpg` : le beffroi et la place du conseil à l'aube, le bûcher la nuit du vote,
  l'entrée de la mine de Lueur avec son chevalement, une ruelle la nuit avec le Rongeur près du puits.
- `planche_personnages.jpg` : un survivant par rôle, chacun avec une silhouette et un accessoire qui se lisent de loin
  (voile clair de la Voyante, chapeau et arquebuse du Chasseur, capuche ocre de la Petite Fille, bec du Médecin,
  tablier et fioles de l'Apothicaire, cloche du Sonneur, lanterne bénite du Garde, hotte de Lueur du Mineur), et le Rongeur à l'échelle.
- `planche_rongeur.jpg` : le Rongeur de profil et de face devant la Petite Fille : maigre, voûté, côtes saillantes,
  veines de Lueur. Inspiré du loup-garou et de l'irradiation, pas d'un design existant.

Palette appliquée : feu orangé = sécurité, bleu pâle = Lueur (danger, richesse), le reste désaturé.
Le rouge reste réservé au sang et aux traces du monstre.

## Reproduire
```
python3 tools/blender/concept_art.py
```
Rendus bruts dans `out/concept_art/` (≈ 8 min sur 4 cœurs CPU), planches dans `docs/concept_art/`.
`python3 tools/blender/concept_art.py -- out/concept_art lieu_mine_lueur` ne rend qu'une scène.
