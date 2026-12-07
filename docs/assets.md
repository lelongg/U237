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
- Personnages haute définition (`tools/blender/hero.py`, remplace `survivors.py` rôle par rôle ; le Chasseur est le premier) :
  le corps vient des Universal Base Characters de Quaternius (CC0, `tools/blender/third_party/quaternius_ubc/` : visage sculpté,
  mains, yeux, coiffures), recalé sur le squelette UAL par `tools/blender/ubc.py` (os renommés, sommets déplacés selon leurs poids)
  puis aminci (le modèle libre est bâti en « super-héros »). Les vêtements sont des coques tirées du corps (ourlets coupés au plan,
  muscles lissés), des jupes drapées par simulation de tissu (`drape`) et des accessoires modelés. Chaque pièce a une version haute
  (subdivision et plis) cuite sur sa version basse, pièce par pièce, dans un atlas 1024² par personnage : couleur multipliée par l'AO,
  normales, ORM (rugosité, métal). Le corps et les cheveux gardent les textures Quaternius, partagées et réduites à 1024², teintées par
  facteur de couleur glTF. Lancement : `python3 tools/blender/hero.py -- game/assets chasseur` (~2 min par personnage, hors `make_assets.py`).
  Les textures personnage s'importent compressées en VRAM avec mipmaps (`compress/mode=2`, `normal_map=1` pour les normales).
  Grain du tissu : à l'import, `character/outfit_import.gd` (script d'import du `.gltf`) remplace le matériau de la tenue par
  `character/outfit.gdshader` : trame albédo et normale qui se répètent (`textures/detail_cloth_{alb,nor}.png`, UV2 en projection
  boîte de 12 cm) ajoutées aux plis cuits (le détail de `StandardMaterial3D` remplace la normale au lieu de l'ajouter), reflet de
  tissu (rim), masquées par `<clé>_outfit_mask.png` (1 tissu, 0,5 cuir, 0 métal et bois). Tissus simple face, rendus des deux côtés.
  Arme tenue : les bras de `Idle`/`Walk`/`Crouch` prennent une pose fixe à deux mains calculée par IK (`ik_hold` : main droite
  orientée comme sur la poignée d'un pistolet de la UAL, main gauche refermée sous le fût), `Jog_Fwd`/`Sprint` une seconde pose
  où l'arme est relevée en travers de la poitrine ; l'arme est épinglée à la main droite. Aucune arbalète CC0 de qualité trouvée
  (OpenGameArt, Poly Haven, Quaternius) : elle est modelée d'après une arbalète de chasse du XVe siècle.
  Une seule couche drapée par personnage. Les pans (`"skirt"`) sont pesés sur des chaînes d'os `Skirt<i>_<j>` ajoutées au
  squelette (`skirt_rig`) et animés en jeu par `SpringBoneSimulator3D` avec des capsules sur cuisses et tibias
  (`HumanVisual._add_springs`).
  Contrôle des pénétrations : `HERO_REPORT=<dossier> python3 tools/blender/hero.py ...` mesure à chaque 3e image de `Idle`, `Walk`,
  `Jog_Fwd` et `Death01` les sommets de tenue entrés dans le corps (peau visible traversée, accessoire enfoncé, pièce lâche
  qui traverse le pantalon) et écrit `clip_<clé>.json` (pires images et sommets) et `clip_<clé>.blend`. En jeu, `hero_springs.json`
  mesure à chaque image la distance entre les pans et les capsules des jambes (`AssetGallery.clearance`).
  Revue : scénario `hero_chasseur.json` (face, 3/4, dos, visage, mains, tissu, jour et nuit, marche ; `AssetGallery.show_member`).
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

## Barre de qualité (personnages et décor, 2026-12)
Convenue entre les threads personnages et ville, pour viser un rendu de jeu actuel au lieu de primitives.
- Source haute définition (remaillage, subdivision, plis, simulation de tissu) cuite sur un modèle bas poly : normales + AO
  (+ usure des arêtes). Jamais une surface unie sans texture de plus de 0,5 m.
- Textures cuites en PNG par Blender (jamais de JPEG réencodé) : 1024² par personnage, 512 à 1024² par élément de décor,
  grain venu de matériaux PBR Poly Haven pendant la cuisson.
- Visages et mains crédibles : base sculptée (Quaternius UBC, CC0), pas de sphères assemblées.
- Budgets du tableau ci-dessus inchangés, LOD générés par Godot à l'import. Un personnage = un atlas de tenue + matériaux partagés
  (peau, cheveux, yeux) + `PlayerColor`.
- Décor : pas d'arête de boîte parfaitement vive à moins de 5 m (chanfrein), silhouettes irrégulières, trim sheet partagée plutôt
  que des matériaux en plus (section tenue par le thread ville).
- Vérification : planche concept art / jeu (Forward+ et Compatibility) dans chaque PR.

## Review d'un asset
Avant merge, la PR contient une capture in-game de l'asset (scénario dédié si besoin) et on vérifie :
- debout, à la bonne échelle à côté du joueur, origine au sol, rien qui flotte ou s'enfonce ;
- collision cohérente avec le visuel (le joueur ne traverse pas, ne bute pas sur du vide) ;
- dans le budget ;
- conforme à l'art bible (`docs/vision.md`). Un nouvel élément de style (palette, silhouette, ambiance)
  passe par le producteur : label `needs:producer` et capture dans la PR.
