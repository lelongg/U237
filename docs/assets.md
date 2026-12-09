# Assets

## Pipeline
- Les modèles sont générés par script : `tools/blender/*.py` (bpy) → `game/assets/*.glb`.
  Le script est la source de vérité, le `.glb` est un artefact régénéré par `make_assets.py`.
- Les props texturés (`tools/blender/props.py`, helpers dans `kit.py`) sortent en `.gltf` + `.bin` avec des textures
  partagées dans `game/assets/textures/` : un `.glb` embarque ses textures et Godot les extrait en double pour chaque asset.
  Textures sources : Poly Haven CC0, 512 px, dans `tools/blender/textures/polyhaven/` (licence à côté).
  Ne jamais modifier les pixels d'une image dans Blender (ses JPEG réencodés ne se chargent pas dans Godot) :
  la teinte et la crasse passent par la couleur de sommet.
- Le Rongeur se fait en deux temps. `python3 tools/blender/rongeur.py -- out/rongeur` sculpte la version haute
  définition (~1,2 M faces) : l'anatomie est un champ de distance signé (`rongeur_sdf.py`, numpy) où chaque muscle,
  os, côte, vertèbre, doigt et partie du crâne est une primitive (ellipsoïde, cône arrondi) fondue aux autres par union
  lisse, puis maillée par marching cubes (scikit-image). Viennent ensuite les veines et le grain par déplacement, les
  plaques de peau qui pèlent en écailles sur le dos et l'extérieur des bras (graines réparties sur la surface, chaque
  plaque se soulève vers le bas et l'arrière), dents et griffes courbes, yeux, lambeaux pendants, et un matériau de
  peau procédural (marbrures, craquelures, crinière, mauve aux extrémités, bouche humide). Cache
  `out/rongeur/rongeur_high.blend`, rendus Cycles nommés dans `SHOTS` (`rongeur.py -- out/rongeur front,side,back,head`).
  Puis `python3 tools/blender/rongeur_game.py -- out/rongeur/rongeur_high.blend game/assets` réduit le corps à ~10,5 k
  triangles (~14 k avec dents, griffes, yeux et lambeaux, un seul matériau), cuit couleur (AO multipliée), normales,
  rugosité (`rongeur_orm.png`, vert) et émission des yeux en 1024² dans `game/assets/textures/rongeur_*.png`
  (import Godot : VRAM compressée, mipmaps, normal map), pose le squelette (17 os + `jaw`, poids automatiques sur la
  coque du corps puis transfert aux pièces) et les animations `idle`, `run`, `attack`, et exporte `char_rongeur.gltf`.
  Les quatre membres sont tenus par IK (`limb_targets` : mains et pieds gardent leur orientation au sol) : au repos ils
  restent plantés, au galop les cibles restent au sol pendant l'appui et reculent à `RUN_SPEED` (6,5 m/s, la vitesse du
  monstre), à l'attaque les pieds restent plantés et les mains frappent devant ; la pose est cuite en FK (`nla.bake`).
  `MonsterVisual` règle la vitesse de lecture sur la vitesse mesurée, donc les appuis ne glissent pas.
  Contrôle automatique de déformation à chaque export (`deform_report.json` à côté du `.blend` haut, le script échoue
  au-delà de `LIMITS`) : étirement et écrasement des arêtes, faces retournées par rapport à la rotation de leur os,
  sommets sous le sol, intersections entre avant-bras / tibias / mains / pieds et le torse.
  Aucune bibliothèque libre n'a de course à quatre pattes en appui sur les poings (UAL 2 n'a qu'une marche de zombie).
  Les deux étapes prennent ~5 min sans GPU, elles ne sont pas dans `make_assets.py`.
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
  Porte ouverte à tous, jour et nuit ; vue de guet réservée au Sonneur. Scénarios : `belfry_room.json`, `belfry_climb.json`, `belfry_lookout_role.json`.
  Visite jour/nuit : `game/gallery/city_tour.tscn`, scénario `city_tour.json`.
- Les personnages jouables (`tools/blender/survivors.py`, lancé par `make_assets.py`) partagent le squelette et les
  animations de la Universal Animation Library de Quaternius (CC0, `tools/blender/third_party/quaternius_ual/`) :
  pas d'animation faite à la main. Chaque rôle est habillé sur le mannequin de la bibliothèque (vêtements tirés de
  sa surface, têtes et accessoires modelés), les poids viennent du mannequin par transfert de données, les objets
  rigides (arbalète, bâton, queue) sont épinglés à un os. Les tissus utilisent `linen_grey` / `wool_grey`
  (textures Poly Haven passées en gris hors Blender) teintés par la couleur de sommet, pour que chaque rôle ait sa
  couleur dominante. Le matériau `PlayerColor` (brassards) prend la couleur du joueur en jeu. Sorties :
  `char_chasseur`, `char_petite_fille`, `char_sonneur`, `char_mage` (elfe, robe bleu nuit, grimoire),
  `char_apothicaire` (gnome, gilet ocre, fioles), `char_garde` (demi-orc, armure acier, tabard bleu-gris, bouclier à la cloche),
  `char_mineur` (nain trapu, barbe rousse, pioche, lanterne de Lueur) et `char_villageois` pour les rôles sans modèle.
  Les races trapues gonflent le torse du mannequin (`base_body(bulk=...)`) au lieu d'une échelle non uniforme du squelette.
  Godot retire le suffixe `_Loop` des animations et les met en boucle (`Idle`, `Walk`, `Jog_Fwd`, `Death01`...).
  `character/human_visual.gd` choisit le modèle selon `role_title` et l'animation selon la vitesse mesurée.
  Galerie : scénario `cast_gallery.json` (face, dos, marche, course, mort, jour et nuit).
- Les indices (sang, boue, bile, griffures ; les deux cases de poussière de Lueur de l'atlas ne servent plus) sont des décalques : `python3 tools/textures/clue_decals.py` écrit l'atlas
  `game/assets/decals/clue_decals_{albedo,normal,rough}.png` (4 x 4 cases de 512 px, compressé VRAM avec mipmaps). Aucune bibliothèque CC0
  n'a de décalques de sang ou d'empreintes de pattes : les formes sont générées (métaboules, bruit, gouttes radiales, coulures),
  la boue prend la matière Poly Haven `brown_mud_02`. `game/clues/clue_decals.gd` pose des quads alpha (pas de nœud `Decal`, absent du
  renderer Compatibility) au sol et sur le mur le plus proche par raycast sur le calque 1, réduits s'ils débordent d'une marche ou
  d'un soubassement ; un maillage par indice. `decal_material.tres` est réutilisable pour la boue et les flaques du décor.
  Galerie : scénario `clue_decals.json` (jour et nuit, plusieurs angles).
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
  Contrôle des déformations : le même rapport compte les arêtes de tenue étirées (> 1,6x) ou écrasées (< 0,55x) par rapport
  à la pose de repos (`stretch`, par pièce). Les pièces marquées `"smooth"` (gilet, col, pourpoint) ont leurs poids lissés après
  le transfert (`smooth_skin`) : sinon un sommet saute de la colonne au bras et fait un éclat à l'épaule. Les avant-bras ont
  un os de torsion (`DEF-forearm_twist`, `twist_rig`) qui reprend la rotation du poignet. Un accessoire long sur le dos
  (`"span"`, le carquois) est pesé entre haut et bas de la colonne pour suivre la cambrure en course.
  Ponts : le rapport donne aussi, par animation, l'arête qui s'allonge le plus (plus de 2x, en cm, champ `bridges`) ; un pont de
  plusieurs cm signale une pièce accrochée à deux os éloignés (revers de botte pris par l'autre jambe, toile d'entrejambe).
  Les pièces de jambe (`"legs"`, ou `"side"` pour une pièce d'un seul côté) n'ont pas le droit aux os de l'autre jambe (`one_side`).
  Bottes : tige tirée du corps, revers, sangles et boucles en anneaux ajustés à la jambe par lancer de rayons (`leg_band`),
  semelle et talon séparés (`legs(..., sole_m=, buckle_m=)`).
  Revue : scénario `hero_chasseur.json` (face, 3/4, dos, visage, mains, tissu, jour et nuit, marche ; `AssetGallery.show_member`).
  Chaque rôle a son script `tools/blender/hero_<rôle>.py` qui importe `hero` sans le modifier.
  Roublard, ex-Petite Fille (`hero_petite_fille.py`, kobolde d'1 m : squelette humain réduit par `scale=1/1.83`) : le corps UBC n'est pas affiché,
  la tête est sculptée en métaballes (crâne, museau, mâchoire, arcades) puis remaillée en voxels et cuite avec les cornes et des yeux
  à pupille fendue (couleur par sommet) ; écailles procédurales (Voronoi) sur la tête, les mains, les pieds, le cou et la queue ;
  griffes épinglées aux dernières phalanges et aux orteils. La queue est pesée sur une chaîne d'os `Tail_<j>` animée en jeu par le
  même `SpringBoneSimulator3D` que les pans (`HumanVisual._add_tail`). Revue : `hero_petite_fille.json` (solo, face, 3/4, profil,
  dos, visage, jour et nuit, marche, course, mains, pieds, mort).
  Sonneur : `tools/blender/hero_sonneur.py` (`python3 tools/blender/hero_sonneur.py -- game/assets`, mêmes contrôles avec `HERO_REPORT`),
  bossu (bosse sculptée sur le corps, dos courbé dans les animations), une seule couche drapée : la cape, construite en tombant
  de la bosse (pas de simulation de tissu : le tissu se froissait entre les bras en T), haut pesé sur la colonne, bas sur les ressorts.
  Les coques des jambes ne croisent plus l'axe du corps (genoux et cuisses quasi jointifs : un sommet passé de l'autre côté prenait
  les poids de l'autre jambe), les sommets envoyés loin du corps par la décimation sont supprimés (`prune`). Bottes de `legs(..., sole_m=)`
  dont les anneaux (`leg_band`) sont bornés à l'axe du corps (`separate_legs`). Le rapport `HERO_REPORT` compte aussi la cape (pièce lâche).
  Besace et rouleau de corde épinglés aux cuisses : hors du balancement des mains et sans percer la cape.
  Revue : `hero_sonneur.json` (vues fixes, gros plans cloche, emblème, bottes, hanches ; marche et course animées avec les ressorts,
  `AssetGallery.clearance` > -0,02).
  Apothicaire (`hero_apothicaire.py`, gnome de 1,10 m) : le personnage est bâti aux proportions humaines puis déformé
  (`warp` : jambes ×0,62, torse ×0,85, tête ×1,3, bras raccourcis) avec son squelette, après la cuisson et le transfert des poids ;
  les os sont posés tous ensemble, liaisons coupées, sinon un enfant connecté est déformé deux fois. Les translations de
  `DEF-hips` des animations suivent la hauteur de hanche. Gilet en volume tiré des sections du corps (`hull_loft`) plutôt
  qu'en coque : une coque sous une autre coque la traverse après décimation. Rien de rigide devant les hanches (les cuisses le
  traversent en course) : fioles sur le baudrier, sacoche dans le dos. Revue : `hero_apothicaire.json` (toutes les faces, visage,
  fioles, jour et nuit, course avec mesure des pans).
  Voyante (`hero_voyante.py`, `python3 tools/blender/hero_voyante.py -- game/assets`) : gobeline de 1,2 m sculptée dans la tête
  UBC (tête agrandie de 30 %, nez crochu, longues oreilles qui sortent de la capuche, peau olive), membres amincis. Capuche
  en loft (pas une coque : les coutures UV de l'import glTF fendent les coques tirées de la tête, d'où `welded_shell` qui
  soude les sommets), robe prune avec l'œil dans le dos, jupe drapée unique sur ressorts. Bâton-orbe tenu d'une main :
  le bras du bâton prend la pose `Idle_Torch` corrigée par IK pour tenir le poing sur le côté, l'autre bras garde l'animation ;
  le cœur de l'orbe reste hors atlas avec un matériau émissif, pour luire la nuit. Revue : scénario `hero_voyante.json`
  (face, 3/4, dos, visage, mains, pieds, orbe, tissu, jour et nuit, marche).
  Garde (`hero_garde.py`, demi-orc de 1,95 m) : l'armure est faite de pièces rigides posées sur un seul os (`limb_loft` :
  sections du membre mesurées sur le corps, en arc pour les lames d'épaulière ; cuirasse sur `DEF-spine.002`), car une coque
  d'acier pesée comme la peau se plisse quand les bras descendent. Les matériaux d'acier gardent `Metallic` à 0 pendant la
  cuisson (`flat_metal`) : la passe de couleur diffuse d'un métal sort noire, le métal passe par la carte ORM. Lanterne
  `wooden_lantern_01` et bouclier `kite_shield` Poly Haven (CC0, `fetch_models.fetch`), le bouclier repeint en bleu-gris avec
  l'emblème cloche et muraille. Pans du tabard devant et derrière seulement, ressorts élargis (`SKIRT` comme l'Apothicaire).
  Revue : `hero_garde.json` (toutes les faces, visage, mains, nuit, course avec mesure des pans).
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

Téléchargement web (2026-12-08, #209) : les normales et rugosités des personnages et des atlas partagés (props, panneaux, décalques, falaise, terrain) sont importées à demi-résolution (`process/size_limit` dans leur `.import` : 512 pour une texture 1024², 1024 pour un atlas 2048²) ; l'albédo garde sa résolution. Une nouvelle normale ou rugosité de 1024² ou plus suit la même règle. Les textures de matériaux Poly Haven qui se répètent (pavés, toits, enduit) gardent 1024².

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

## Budget de rendu par image (téléphone)
Mesuré par le scénario `perf_village.json` (nœud `Perf`, `game/perf/render_stats.gd`) en qualité basse, renderer
Compatibility (celui du web) : `tools/run_scenario.sh game/scenarios/perf_village.json --renderer gl_compatibility`.
Les chiffres comptent toutes les passes (image + ombres) et les personnages.

| Mesure | Budget qualité basse |
|---|---|
| Draw calls | ≤ 450 (360 au pire, au point d'apparition, le 2026-12-09) |
| Triangles (primitives) | ≤ 620 k (cible 250 k) |
| Lumières omni visibles | ≤ 16, sans ombre |

Le plafond de triangles est passé de 420 k à 550 k avec les maisons à encorbellements, soubassements et murets détaillés, puis à 560 k avec les âtres noircis et les battants de porte ajustés (#226, 551 k au point d'apparition, HUD compris) : un téléphone milieu de gamme
tient largement ce débit de sommets, ce sont les draw calls qui limitent. Les maisons n'ont pas de biseaux ; au-delà de 30 m, `District` affiche la version allégée de chaque quartier (`env_village_<n>_far`, sans petits éléments ni soubassements, `visibility_range`).

Un draw call = une surface (un matériau) d'un maillage, par passe. Ce qui coûte le plus :
- les ombres du soleil (chaque cascade redessine tout ce qu'elle couvre) ;
- les matériaux : un quartier fusionné `env_village_<n>` compte 6 matériaux (4 pour sa version allégée), un personnage 10 à 12.
  Un matériau de plus dans `kit.py` ou `survivors.py` coûte un draw call par quartier ou par personnage dans l'image :
  préférer la couleur de sommet.

Calques du village : les neuf matériaux opaques des quartiers (enduit, ardoise, tuiles, fer, bois, bois sombre, colombages,
pierre, suie) n'en font plus qu'un, `village_layers`, au rendu par `district/village_layers.gdshader`. Ses textures sont des
`Texture2DArray` (importeur `2d_array_texture`, une tranche par matériau) faites par `tools/textures/village_layers.py` :
albédo 1024², détail fin (enduit, ardoise, tuiles, 1024²) et détail grossier (les autres, 512², plus le bruit de l'usure en
dernière tranche), détail rangé R = rugosité, G = normale y, B = métal, A = normale x. `village_env.py` (`_use_layers`) met
le numéro de calque dans un second jeu d'UV (`UV2.x`) et passe ces faces sur `village_layers` ; `District._chunk_visual` pose le
`ShaderMaterial`, `Weathering` lui donne l'usure de chaque calque (`weather`, `wet_roughness`). Le fer et l'enduit ignorent la
couleur de sommet (`vertex_white`) : avant, l'import Godot l'ignorait déjà pour le fer et pour l'enduit de six quartiers sur
quinze (premier matériau du fichier), d'où l'enduit crème que le producteur connaît. 430 → 360 draw calls au point
d'apparition. Ajouter un matériau de quartier : l'ajouter à `FINE` ou `COARSE` du générateur, relancer
`python3 tools/textures/village_layers.py` puis le village. Piège : quand seul le `.bin` d'un glTF change, Godot ne réimporte
pas ; effacer `game/.godot/imported/env_village_*` avant `godot --import`.

Passe d'ombre : `ShadowProxy` (`game/perf/shadow_proxy.gd`) donne à chaque maillage qui projette une ombre (décor de `District`,
personnages de `HumanVisual`) un double `ShadowProxy` en `SHADOWS_ONLY`, toutes ses surfaces opaques fusionnées en une par mode de
culling (les surfaces en alpha scissor gardent la leur, les squelettes sont partagés) ; l'original ne projette plus. Une ombre coûte
ainsi 1 à 3 draw calls par objet au lieu d'un par matériau (641 → 405 au point d'apparition, images identiques). Fusion faite au
chargement (~0,2 s sur le cloud, une fois par maillage, gardée d'une partie à l'autre).
Le double n'a pas de LOD (les recalculer au chargement coûterait trop) : la passe d'ombre dessine les maillages en pleine
définition, +50 k triangles au point d'apparition (602 k), d'où le plafond porté de 560 k à 620 k. Échange voulu : sur WebGL,
le coût d'un draw call côté processeur pèse bien plus que 50 k triangles côté GPU.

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
- pour les props de rue, des modèles CC0 tout faits (Poly Haven, Quaternius, Kenney) plutôt qu'un modèle maison ;
- aucun élément d'architecture devant une ouverture : corbeaux, poteaux et volets laissent libres portes et fenêtres
  (`ground_floor()` renvoie les ouvertures que `corbels()` évite) ; un volet couvre la moitié de sa fenêtre ;
- des contacts crédibles : ombre de contact au sol (`village_env.contact_skirt` : bande de pavés de 0,85 m au pied des maisons,
  murets, beffroi, puits et props, assombrie contre le mur par couleur de sommet), occlusion ambiante cuite par sommet dans les quartiers (`village_env._bake_ao`, rayons sur
  les maisons, murets, props et le sol, visible aussi en Compatibility) et SSAO en qualité haute.

Props de rue : `fetch_models.py` télécharge les modèles Poly Haven (glTF 1k, cache non versionné
`third_party/polyhaven_models/`), `prop_atlas.py` range leurs textures dans un atlas 2048 commun (`props_atlas*`,
métal assombri dans l'albédo), `street_props.py` les allège (décimation), les pose au sol et exporte `street_<nom>.gltf`
et leurs tailles (`district/street_props.json`). `village.py` place le bric-à-brac le long des façades (`clutter`),
fusionné dans les quartiers (un seul matériau) ; `district.gd` lui donne une boîte de collision.
Les objets composés (sacs en toile de jute, bois de chauffe, caisses empilées) sont montés par `street_props.py` sur des
cases de l'atlas tirées de textures Poly Haven (`hessian_230`, `bark_brown_01`, répétées dans la case) ; pioche et pelle
sont inclinées contre le mur. Un objet de plus de 700 triangles se justifie : la vue de départ est à 534k pour 550k.
Lanternes sur potence : `street_wall_lantern.gltf` (lanterne Poly Haven, vitre en `glass_warm`, potence en fer),
emplacement par modèle de maison (`house_models.json` → `lantern`, à côté de la porte, entre deux corbeaux),
choisies par `village.py` (`lanterns`, une tous les 6,5 m au plus) et fusionnées dans les quartiers ; `district.gd` y met
une `FireLight` du groupe `torch` (éteinte le jour). Boue et flaques : atlas `tools/textures/ground_decals.py`,
taches posées dans les rues par `village.py` (`mud`), un seul mesh transparent (`district/street_mud.gd`).
`python3 tools/level/village.py --dress` refait bric-à-brac, lanternes et boue sans déplacer les maisons
(sans `--dress`, tout le village est replanifié : les maisons peuvent bouger).
Galeries de review : `house_gallery.json` (toutes les maisons, jour et nuit), `city_tour.json` (la ville),
`street_dressing.json` (rues à hauteur de porte, jour et nuit).

## Review d'un asset
Avant merge, la PR contient une capture in-game de l'asset (scénario dédié si besoin) et on vérifie :
- debout, à la bonne échelle à côté du joueur, origine au sol, rien qui flotte ou s'enfonce ;
- collision cohérente avec le visuel (le joueur ne traverse pas, ne bute pas sur du vide) ;
- dans le budget ;
- conforme à l'art bible (`docs/vision.md`). Un nouvel élément de style (palette, silhouette, ambiance)
  passe par le producteur : label `needs:producer` et capture dans la PR.
