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
  Sous-sol (`tools/level/underground.py`, appelé par `village.py`) : tunnels miniers boisés à -3 m sous le village
  (roche, cadres de bois, rails), trois escaliers à garde-corps (rue basse, rue de la mine, quai), un cul-de-sac
  éboulé côté fleuve, et galerie de mine depuis l'entrée de la falaise jusqu'à une salle de Lueur. Le script écrit
  les boîtes de collision, les zones intérieures et les lueurs dans `village_layout.json` (clé `tunnels`) ;
  `village_env.py` construit `env_tunnels` et `env_mine` à partir des mêmes boîtes et perce le sol et la falaise.
  Un mur n'est prolongé au-delà de son arête qu'à un angle saillant (sinon il dépasse dans le passage).
  Sous terre, `PhaseLighting.set_underground` passe l'éclairage local à la nuit quelle que soit la phase.
  Scénarios : `underground.json`, `tunnel_stairs.json` (descente des trois escaliers).
  Le beffroi (5 m de côté, `tools/level/belfry.py`, appelé par `village.py`, clé `belfry` de `village_layout.json`) est creux
  jusqu'à la chambre des cloches (10,4 m) : escalier de 7 volées le long des murs, paliers d'angle, garde-corps
  (pentes à 36,6°, sous la limite de 45° du `CharacterBody3D`), trémie dans le plancher du haut, garde-corps entre les piliers
  et collision de la cloche. `buildings.py` `belfry()` et `district.gd` `_build_belfry()` lisent les mêmes boîtes ;
  `BelfryTop.contains()` (`district/belfry_top.gd`) dit si un personnage est dans la chambre des cloches (guet et cloche du Sonneur).
  Grille de nuit réservée au Sonneur à la porte. Scénarios : `belfry_room.json`, `belfry_climb.json`.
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
- Les indices (sang, boue, Lueur, bile, griffures) sont des décalques : `python3 tools/textures/clue_decals.py` écrit l'atlas
  `game/assets/decals/clue_decals_{albedo,normal,rough}.png` (4 x 4 cases de 512 px, compressé VRAM avec mipmaps). Aucune bibliothèque CC0
  n'a de décalques de sang ou d'empreintes de pattes : les formes sont générées (métaboules, bruit, gouttes radiales, coulures),
  la boue prend la matière Poly Haven `brown_mud_02`. `game/clues/clue_decals.gd` pose des quads alpha (pas de nœud `Decal`, absent du
  renderer Compatibility) au sol et sur le mur le plus proche par raycast sur le calque 1, réduits s'ils débordent d'une marche ou
  d'un soubassement ; un maillage par indice. `decal_material.tres` est réutilisable pour la boue et les flaques du décor.
  Galerie : scénario `clue_decals.json` (jour et nuit, plusieurs angles).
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

## Budget de rendu par image (téléphone)
Mesuré par le scénario `perf_village.json` (nœud `Perf`, `game/perf/render_stats.gd`) en qualité basse, renderer
Compatibility (celui du web) : `tools/run_scenario.sh game/scenarios/perf_village.json --renderer gl_compatibility`.
Les chiffres comptent toutes les passes (image + ombres) et les personnages.

| Mesure | Budget qualité basse |
|---|---|
| Draw calls | ≤ 720 (cible 450 après l'atlas de matériaux) |
| Triangles (primitives) | ≤ 500 k (cible 250 k) |
| Lumières omni visibles | ≤ 16, sans ombre |

Le plafond de triangles est passé de 420 k à 500 k avec les maisons à encorbellements (PR maisons) : un téléphone milieu de gamme
tient largement ce débit de sommets, ce sont les draw calls qui limitent. Les maisons n'ont pas de biseaux pour rester sous ce plafond.

Un draw call = une surface (un matériau) d'un maillage, par passe. Ce qui coûte le plus :
- les ombres du soleil (chaque cascade redessine tout ce qu'elle couvre) ;
- les matériaux : un quartier fusionné `env_village_<n>` compte 15 matériaux, un personnage 10 à 12.
  Un matériau de plus dans `kit.py` ou `survivors.py` coûte un draw call par quartier ou par personnage et par passe :
  préférer la couleur de sommet.

## Qualité graphique
`GraphicsQuality` (`game/perf/`, nœud de `main.tscn`) applique un `QualityPreset` : `quality_low.tres` ou
`quality_high.tres`. Basse sur téléphone (`web_android`, `web_ios`, `mobile`), haute ailleurs. Forcer :
`--quality=low` après `--` (`run_scenario.sh --quality low`), `?quality=low` dans l'URL du build web, ou
`GraphicsQuality.set_level()`.

| Réglage | Basse | Haute |
|---|---|---|
| Résolution 3D (`scaling_3d_scale`, bilinéaire) | 70 % | 100 % |
| Seuil de LOD (`mesh_lod_threshold`) | 4 px | 1 px |
| Ombres du soleil | orthogonale, 25 m | 4 cascades, 60 m |
| Props (groupe `detail`) affichés jusqu'à | 25 m | 45 m |
| Braseros (groupe `torch`) éteints en fondu au-delà de | 20 m | 40 m |
| SSAO, glow, brouillard volumétrique (`QualityPreset.ssao`, `glow`, `volumetric_fog`) | non | oui |

Le décor posé par `District._visual` est dans le groupe `scenery` (`QualityPreset.scenery_shadows` coupe ses ombres,
~-250 draw calls, refusé par le producteur : les maisons gardent leur ombre sur téléphone), les props dans `detail`. La nuit, le soleil ne projette plus d'ombre quelle que soit la qualité (`LightingPreset.sun_shadows`) :
à cette intensité elles ne se voient pas et coûtaient deux tiers des draw calls.

## Éclairage
`game/cycle/world_environment.tres` est l'environnement commun (`main.tscn`, `city_tour.tscn`) : ciel en panorama
(`phase_sky.gdshader`, ciels HDRI Poly Haven ramenés en JPG par `tools/blender/skies.py`), tonemap AgX, brouillard en
hauteur et volumétrique. Chaque phase (`lighting_*.tres`) règle ciel, soleil, brouillard, feux (`torch_energy`) et fenêtres
(`window_glow` : émission des matériaux `window_lit`, `glass_warm`, `ember`). Le jour, feux et fenêtres sont éteints.
Les braseros instancient `district/fire.tscn` : flammes en particules et lumière `FireLight` qui vacille.

## Barre de qualité du décor
Référence : concept arts de `livraison_01` (style, lieux) et style A clair-obscur de `docs/vision.md`.
Un élément de décor est refusé s'il ressemble à un assemblage de boîtes. On attend :
- des silhouettes lisibles et irrégulières : encorbellements, étages et toits de hauteurs variées, pignons, croupes,
  lucarnes, tourelles, cheminées ; aucune maison identique à sa voisine dans une rue ;
- des matériaux texturés Poly Haven (CC0) à l'échelle réelle, teintés par couleur de sommet ; pas de couleur unie ;
- des fenêtres à vitraux sertis de plomb (`trim_textures.py`), éteintes le jour, allumées la nuit
  (`LightingPreset.window_glow`) ;
- des feux animés (`district/fire.tscn` : flammes en particules, lumière `FireLight` qui vacille), éteints le jour
  (`LightingPreset.torch_energy`) ;
- aucune interpénétration ni trou : `tools/level/check_village.py` doit afficher « village OK » ;
- pour les props de rue, des modèles CC0 tout faits (Poly Haven, Quaternius, Kenney) plutôt qu'un modèle maison.
Galeries de review : `house_gallery.json` (toutes les maisons, jour et nuit), `city_tour.json` (la ville).

## Review d'un asset
Avant merge, la PR contient une capture in-game de l'asset (scénario dédié si besoin) et on vérifie :
- debout, à la bonne échelle à côté du joueur, origine au sol, rien qui flotte ou s'enfonce ;
- collision cohérente avec le visuel (le joueur ne traverse pas, ne bute pas sur du vide) ;
- dans le budget ;
- conforme à l'art bible (`docs/vision.md`). Un nouvel élément de style (palette, silhouette, ambiance)
  passe par le producteur : label `needs:producer` et capture dans la PR.
