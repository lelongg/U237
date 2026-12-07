# Assets

## Pipeline
- Les modèles sont générés par script : `tools/blender/*.py` (bpy) → `game/assets/*.glb`.
  Le script est la source de vérité, le `.glb` est un artefact régénéré par `make_assets.py`.
- Les props texturés (`tools/blender/props.py`, helpers dans `kit.py`) sortent en `.gltf` + `.bin` avec des textures
  partagées dans `game/assets/textures/` : un `.glb` embarque ses textures et Godot les extrait en double pour chaque asset.
  Textures sources : Poly Haven CC0, 512 px, dans `tools/blender/textures/polyhaven/` (licence à côté).
  Ne jamais modifier les pixels d'une image dans Blender (ses JPEG réencodés ne se chargent pas dans Godot) :
  la teinte et la crasse passent par la couleur de sommet.
- Le Rongeur se fait en deux temps : `python3 tools/blender/rongeur.py -- out/rongeur` sculpte la version haute
  définition (blockout d'ellipsoïdes, remaillage voxel, détails par déplacement, lambeaux), la met en cache dans
  `out/rongeur/rongeur_high.blend` et en fait un rendu Cycles ; puis
  `python3 tools/blender/rongeur_game.py -- out/rongeur/rongeur_high.blend game/assets` réduit à ~12 k triangles,
  cuit couleur et normales en 1024², pose le squelette (poids automatiques par un proxy étanche) et les animations
  `idle`, `run`, `attack`, et exporte `char_rongeur.glb`. Les deux étapes prennent une dizaine de minutes sans GPU,
  elles ne sont pas dans `make_assets.py`.
- Le plan du village vient de `tools/level/village.py` (Python + shapely, sans Blender) : rues en polylignes,
  placettes, limites (falaise et mine au nord, fleuve et pont à l'est, rempart et porte au sud, quartier brûlé
  à l'ouest). Les îlots entre les rues sont découpés en parcelles (découpe récursive par le grand axe, comme les
  générateurs de villes procéduraux) et chaque parcelle reçoit une maison alignée sur sa rue ; le reste de la
  façade devient un mur de jardin. Il écrit `game/district/village_layout.json` (maisons, murs, props, points de
  passage des bots) et, avec un chemin en argument, un plan PNG.
  `python3 tools/level/village.py plan.png` puis `make_assets.py` (la falaise, le fleuve, les ruines, le sol et la
  silhouette lisent ce JSON).
- Les bâtiments (`tools/blender/buildings.py`) : 12 maisons à colombages sur 6 gabarits `env_house_<gabarit><n>`
  (façade et porte vers -Z Godot), le beffroi, les tronçons de rempart et la porte murée, les gravats.
  `game/district/house_models.json` (écrit par le script) donne pour chaque gabarit les modèles, leur hauteur
  d'avant-toit, la porte, la pièce et les boîtes de collision (`solids` : murs et étages, `furniture` : meubles).
  Le rez-de-chaussée est creux : porte ouverte de 1,3 x 2,3 m, foyer, table et bancs, lit, étagères. Le décor du village (`tools/blender/village_env.py`) : falaise et entrée de mine, fleuve, quai et
  pont, quartier brûlé, sol pavé, murs de jardin, puits, silhouette de la ville au loin (sans collision).
  Pour limiter les draw calls sur téléphone, `village_env.py` fusionne ensuite les maisons et les murs de jardin
  placés par quartier de 20 m (`env_village_<n>`, liste dans `game/district/village_chunks.json`) : un appel de
  rendu par matériau et par quartier au lieu d'un par matériau et par maison.
  `district.gd` instancie ces quartiers et pose ses propres boîtes de collision : le navmesh ne
  dépend que des collisions. Les LOD sont générés à l'import par Godot (`meshes/generate_lods`).
  Sous-sol (`tools/level/underground.py`, appelé par `village.py`) : égouts voûtés à -3 m sous le village, trois
  escaliers à parapets (rue basse, rue de la mine, quai), sortie grillagée sur le fleuve, et galerie de mine depuis
  l'entrée de la falaise jusqu'à une salle de Lueur. Le script écrit les boîtes de collision, les zones intérieures
  et les lumières dans `village_layout.json` ; `village_env.py` construit `env_sewers` et `env_mine` à partir des
  mêmes boîtes et perce le sol et la falaise. Scénario : `underground.json`.
  Visite jour/nuit : `game/gallery/city_tour.tscn`, scénario `city_tour.json`.
- La galerie `game/gallery/asset_gallery.tscn` (scénario `asset_gallery.json`) montre les props de jour et de nuit à côté d'un personnage de 1,8 m.
- Un asset importé de l'extérieur (pack CC0, etc.) va dans `game/assets/third_party/<source>/`
  avec sa licence et son URL d'origine dans un `LICENSE.txt` à côté.

## Conventions
- **Échelle** : 1 unité = 1 mètre. Un personnage adulte fait ~1,8 m.
- **Orientation** : Blender est Z-up, Godot Y-up ; l'export glTF convertit. Dans Godot l'asset est debout,
  face à -Z (l'avant d'un nœud Godot).
- **Origine** : au sol, centrée (les pieds pour un personnage, la base pour un prop).
- **Nommage** : `snake_case`, préfixe de catégorie : `char_`, `prop_`, `env_`, `fx_`, `ui_`
  (ex. `prop_crate.glb`). Les assets existants seront renommés quand ils seront retouchés.
- **Matériaux** : PBR, couleur de base plutôt que textures tant que l'art bible ne demande pas autre chose.

## Budgets (cible téléphone, à confirmer à la vertical slice)

| Catégorie | Triangles | Textures |
|---|---|---|
| Personnage principal | ≤ 15 k | ≤ 1024² |
| Prop | ≤ 2 k | ≤ 512² |
| Élément de décor | ≤ 5 k | ≤ 1024² |
| Scène entière visible | ≤ 150 k | |

`make_assets.py` affiche le nombre de triangles de chaque asset généré pour vérifier le budget.

## Review d'un asset
Avant merge, la PR contient une capture in-game de l'asset (scénario dédié si besoin) et on vérifie :
- debout, à la bonne échelle à côté du joueur, origine au sol, rien qui flotte ou s'enfonce ;
- collision cohérente avec le visuel (le joueur ne traverse pas, ne bute pas sur du vide) ;
- dans le budget ;
- conforme à l'art bible (`docs/vision.md`). Un nouvel élément de style (palette, silhouette, ambiance)
  passe par le producteur : label `needs:producer` et capture dans la PR.
