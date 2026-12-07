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
  `idle`, `run`, `attack`, et exporte `char_rongeur.glb`. Le galop (`run`) est posé par IK : des cibles de mains et de pieds
  restent au sol pendant l'appui et reculent à `RUN_SPEED` (6,5 m/s, la vitesse du monstre), puis la pose est cuite en FK
  (`nla.bake`). `MonsterVisual` règle la vitesse de lecture sur la vitesse mesurée, donc les appuis ne glissent pas.
  Aucune bibliothèque libre n'a de course à quatre pattes en appui sur les poings (UAL 2 n'a qu'une marche de zombie). Les deux étapes prennent une dizaine de minutes sans GPU,
  elles ne sont pas dans `make_assets.py`.
- Les bâtiments de la ville (`tools/blender/buildings.py`, lancé par `make_assets.py`) sont un kit modulaire :
  cinq maisons à colombages `env_house_a..e` (3,4 × 10 m, façade et porte vers +Y Blender, donc -Z Godot),
  le beffroi, trois tronçons de rempart de 6,25 m, la tour d'angle, la porte murée, les gravats, les pavés
  du quartier et la silhouette de la ville au-delà du rempart (`env_skyline`, sans collision).
  `district.gd` les place sur ses cases et garde ses propres boîtes de collision : le navmesh ne dépend
  que des collisions, les visuels peuvent déborder un peu (encorbellements, avant-toits).
  Les LOD sont générés à l'import par Godot (`meshes/generate_lods`).
  Visite jour/nuit : `game/gallery/city_tour.tscn`, scénario `city_tour.json`.
- Les personnages jouables (`tools/blender/survivors.py`, lancé par `make_assets.py`) partagent le squelette et les
  animations de la Universal Animation Library de Quaternius (CC0, `tools/blender/third_party/quaternius_ual/`) :
  pas d'animation faite à la main. Chaque rôle est habillé sur le mannequin de la bibliothèque (vêtements tirés de
  sa surface, têtes et accessoires modelés), les poids viennent du mannequin par transfert de données, les objets
  rigides (arbalète, bâton, queue) sont épinglés à un os. Les tissus utilisent `linen_grey` / `wool_grey`
  (textures Poly Haven passées en gris hors Blender) teintés par la couleur de sommet, pour que chaque rôle ait sa
  couleur dominante. Le matériau `PlayerColor` (brassards) prend la couleur du joueur en jeu. Sorties :
  `char_voyante`, `char_chasseur`, `char_petite_fille`, `char_sonneur`, `char_mage` (elfe, robe bleu nuit, grimoire),
  `char_apothicaire` (gnome, gilet ocre, fioles), `char_garde` (demi-orc, armure acier, tabard bleu-gris, bouclier à la cloche),
  `char_mineur` (nain trapu, barbe rousse, pioche, lanterne de Lueur) et `char_villageois` pour les rôles sans modèle.
  Les races trapues gonflent le torse du mannequin (`base_body(bulk=...)`) au lieu d'une échelle non uniforme du squelette.
  Godot retire le suffixe `_Loop` des animations et les met en boucle (`Idle`, `Walk`, `Jog_Fwd`, `Death01`...).
  `character/human_visual.gd` choisit le modèle selon `role_title` et l'animation selon la vitesse mesurée.
  Galerie : scénario `cast_gallery.json` (face, dos, marche, course, mort, jour et nuit).
- La galerie `game/gallery/asset_gallery.tscn` (scénario `asset_gallery.json`) montre les props de jour et de nuit à côté d'un personnage de 1,8 m.
- Les sons (`tools/audio/make_sounds.py` → `game/assets/sounds/*.ogg`) viennent d'enregistrements CC0
  d'OpenGameArt (dont les packs Kenney et Still North Media) : le script les télécharge (cache `out/audio_cache/`),
  les coupe, les mixe, les met en boucle et les normalise, et synthétise la cloche du beffroi. Les sources, auteurs
  et URL sont dans `game/assets/sounds/LICENSE.txt`. Préfixes : `amb_` (boucles d'ambiance, `loop=true` dans leur
  `.import`), `sfx_` (ponctuels), `ui_`. Ogg Vorbis mono 44,1 kHz, ~1,2 Mo pour toute la banque (budget web).
  Les réglages (bus, volumes, sons de chaque événement, ambiances par phase) sont dans `game/audio/audio_settings.tres`.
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
