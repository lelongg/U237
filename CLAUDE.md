# U237 (Godot 4 + Blender)

## Layout
- `game/` : projet Godot 4.7 (GDScript). `scripts/harness.gd` est un autoload qui rejoue un scénario (`"node": "Characters/@human"` vise le premier joueur humain, utile au serveur dédié).
- `game/character/` (corps commun à tous les personnages ; mort, le corps reste au sol (`Visual` en `top_level`, `corpse_position` répliqué, `body_position()` pour qui cherche le corps) et le personnage devient un fantôme `Ghost` translucide qui flotte au-dessus du sol sans collision et traverse les murs, vu des seuls morts et spectateurs (`Character.ghosts_seen`), muet pour les vivants ; le Prêcheur avec `seer_hear_dead` entend les morts 15 s après chaque sondage ; scénarios `ghost_mode.json`, en ligne `net_ghost_client.json` + `net_ghost_server.json`), `game/player/` (entrées + caméra orbitale qui se recale seule derrière la marche après un court délai sans geste caméra, jamais en marche arrière ; scénarios `camera_auto_follow.json`, `net_camera_auto_follow.json`), `game/district/` (village : `district.gd` lit `village_layout.json`, produit par `tools/level/village.py`, et `house_models.json` ; on entre dans les maisons, une `Area3D` « Indoor » rapproche alors la caméra via `PlayerInput.indoor` ; intérieur unique par maison selon son occupant (7 rôles et métiers), meublé de modèles Poly Haven CC0 par `tools/blender/interiors.py` (atlas `interior_atlas` plein, 64 cases ; `house_interiors.json` : collisions, cachettes `search_spots`, bougie ; `houses[i].occupant` du layout = maison du rôle), affiché à moins de 11 m, seules la bougie et les braises de la pièce où est la caméra s'allument (`district/interior_candles.gd`), scénario `house_interiors.json` ; battant de porte décrit par `door_leaf` dans `house_models.json` ; tunnels miniers à -3 m reliés à la rue par trois puits à échelle (rue basse, porte murée, quai) et à la mine par un quatrième au fond de sa chambre (scénario au doigt `mine_to_tunnels.json`) ; wagonnet du Mineur seul (`district/mine_rails.gd`, réglages `minecart_settings.tres`, modèle `prop_minecart` de `props.py`) : dans un tunnel, le Mineur file sur les rails (`Character.riding()`, fonction pure de la position, de l'entrée et de la vitesse, donc sûre pour le rollback), le joystick se lit dans le sens où regarde le Mineur (`facing`, appliqué dans le tick de rollback, donc le serveur et la prédiction s'accordent même avec du retard), arrêt à 1,5 m du pied d'échelle, gauche/droite choisit l'aiguillage, tirer freine puis recule ; scénarios `minecart_ride.json` (mine → quai au doigt), `net_minecart_client.json` + `net_minecart_server.json` ; échelles (`district/ladder.gd`) : dans le puits, avancer vers le trou descend, revenir vers l'échelle monte, au clavier comme au joystick ; animation d'escalade `assets/anim_climb_ladder.glb` (clip fait par `tools/blender/ladder_climb.py` sur le squelette UAL, aucun clip CC0 d'échelle n'existant), ajoutée à chaque modèle par `HumanVisual` ; caméra de puits `PlayerInput.shaft` au-dessus du grimpeur (`Ladder.viewing`), lanterne au pied de chaque puits ; scénarios `tunnel_ladders.json`, `tunnel_ladder_touch.json`, en ligne `net_ladder_client.json` + `net_ladder_server.json`) et galerie de mine praticable, décrits par `tools/level/underground.py`, zones `Indoor` marquées `District.Place` : dans les tunnels fermés seulement (`PlayerInput.tunnels`), `PhaseLighting.set_underground` passe à l'éclairage souterrain chaud `cycle/lighting_underground.tres` ; la galerie de la mine, ouverte sur le village, garde l'éclairage de la phase et a ses propres lanternes ; lampe frontale du Mineur (`character/headlamp.gd`, réglages dans `minecart_settings.tres`) allumée dans la mine et les tunnels, vue de tous ; scénario `underground_light.json` ; port : canal muré (eau animée `district/canal_water.gdshader`, voûte sous la falaise, porte d'eau dans le mur de peste), rive d'en face et ville haute en maisons du village allégées (`env_skyline`), terrain lointain sans ombres (`env_terrain`), falaise en strates texturée en triplanaire (`district/cliff_rock.tres`) ; matériaux `cliff` et `canal` remplacés à l'exécution par `District._override_materials()` ; scénario `harbour_cliff.json` ; beffroi creux avec escalier jusqu'à la chambre des cloches, `BelfryTop.contains()` (`district/belfry_top.gd`) pour le guet et la cloche du Sonneur, vue d'en haut (`PlayerInput.lookout`) réservée au Sonneur, scénario `belfry_lookout_role.json`), `game/cycle/` (phases Jour / Nuit / Conseil, réglages et éclairage en `.tres`), `game/hud/`, `game/bot/` (cerveau de bot sur `NavigationAgent3D`), `game/match/` (peuple la partie via `MultiplayerSpawner`, tire le porteur), `game/roles/` (pouvoirs : `Carrier` pour la Mue (traces rouges envoyées aux Chasseurs en ligne par `Match._show_trace`, scénario `net_hunter_traces` ; tuer, ou mordre une fois par partie : `Carrier.bite()`, marques et contagion dans `match/bite_marks.gd`, nœud `Match/BiteMarks` : tout porteur et tout mordu porte la marque, la Mue prend une fois sur deux à la tombée de la nuit suivante ; scénarios `mue_bite.json`, en ligne `net_mue_client.json` + `net_mue_server.json` ; muté, le Rongeur voit la nuit : `NightVision` (`roles/night_vision.gd`, filtre d'écran qui éclaircit les ombres en teinte froide, côté client, scénario `night_vision.json`)), `Role` et ses rôles `Seer`, `Hunter`, `Guard` (arrête un personnage 30 s une fois par nuit, réglages `guard_settings.tres`), `Apothecary` (potion et poison), `Miner` (pose une fois par nuit une trappe `MinerTrap` vue de lui seul, qui ne prend que le Rongeur muté, 8 s), `Bellringer` (guet en haut du beffroi, carte `hud/watch_map.gd`), `LittleGirl` (cachette près d'un prop, `Character.hiding`, le Rongeur ne peut ni la débusquer ni l'attaquer, sortie forcée après `hide_seconds` puis `rehide_delay` d'attente ; cachée, vision thermique `ThermalVision` à 25 m à travers les murs, silhouettes anonymes en `material_overlay` sans test de profondeur : humains orange, Rongeur rouge, corps froids) ; `Character.chained` (arrêté ou pris, répliqué) bloque déplacement, mue et attaque ; scénarios `guard_arrest.json`, `miner_trap.json`, `little_girl_thermal.json`, en ligne `net_role_powers_client.json` + `net_role_powers_server.json` ; aucun accès n'est fermé la nuit (tunnels, mine et beffroi ouverts à tous, pour que personne ne reste coincé à la tombée de la nuit) ; rôles publics distribués par `Match.ROLES`, le porteur garde un rôle de couverture), `game/council/` (conseil au beffroi : débat avec vote secret ouvert dès son début et modifiable jusqu'au verdict, chaque bulletin vise une cible et un verdict, brûler ou examiner (`Council.verdicts`) ; si la cible désignée a au moins autant de votes d'examen que de bûcher, elle est examinée devant tous (marque de morsure oui ou non) et personne n'est brûlé (scénario `council_examine.json`), on voit qui a voté mais pas pour qui, le débat s'achève dès que tous les vivants ont voté (scénario `council_secret_vote.json`), bûcher ; `Roster` et `GameRules` dans `match/` tiennent vivants, camps et victoire), `game/gallery/` (galerie d'assets jour/nuit), `game/tasks/` (`TaskBoard` : postes de tâches de jour, une tâche de rôle et une tâche à deux par personnage, qui chargent le pouvoir de nuit ; la tâche à deux se fait avec n'importe quel personnage présent au poste, aucun binôme désigné, et les bots viennent aider qui attend ; chaque poste a une réserve de mini-jeux au doigt dans `tasks/minigames/` (`MinigameCatalog` : titre, script et nombre d'étapes de chaque jeu, `POOLS` par poste ; `TaskBoard.deal` en tire un par poste chaque jour, `force_game` pour un scénario ; `TaskMinigamePanel` ouvert par Travailler ou T, une étape réussie part au serveur qui la valide, `TaskBoard.step` ; « Tester un mini-jeu » du mode debug le lance en entraînement, sans rien envoyer, scénario `debug_minigame.json`) ; les bots gardent la tâche chronométrée ; scénarios `task_*.json`, `net_task_sort_ore`, singe `task_minigame_monkey.json`), `game/upgrades/` (`UpgradeBoard`, serveur : arbres d'amélioration des rôles ; une mission réussie (`reward_mission`) donne au hasard un indice (`clue_earned`) ou un sceau, toujours un sceau au porteur ; chaque sceau tire 3 améliorations du rôle (porteur : Mue et couverture mêlées) dans `upgrade_catalog.tres`, le joueur en garde une (`hud/upgrade_panel.gd`, choix validé par le serveur via `PlayerInput.choose_upgrade`), 3 au plus par partie, tirage au hasard en quittant la nuit, `Character.has_upgrade()` pour les effets, seules les améliorations `implemented` du catalogue sont tirées, `force_upgrade` pour les tests ; scénarios `upgrade_draw.json`, `upgrade_carrier.json`, `upgrade_effects.json`, `upgrade_effects_night.json`, `upgrade_effects_roles.json`, `upgrade_replacements.json`, `upgrade_replacements_mue.json`, `upgrade_bite.json`, en ligne `net_upgrade_client.json` + `net_upgrade_server.json`), `game/clues/` (`ClueBoard` : indices physiques laissés par le Rongeur, corps, empreintes boueuses (le porteur en humain les efface en s'accroupissant, `ClueBoard.start_erase`, scénario `mud_erase.json`, jamais les corps) ; ils disent où et quand, jamais qui, et se découvrent en s'approchant hors de la nuit ; dessinés par `ClueDecals` en décalques posés au sol et sur les murs par raycast, atlas `tools/textures/clue_decals.py`, galerie `gallery/clue_gallery.tscn`, scénario `clue_decals.json`), `game/audio/` (autoload `Sfx` : sons ponctuels par nom de `SoundCue`, 2D, 3D ou diffusés du serveur aux clients ; `Soundscape` : ambiance de chaque phase en fondu, corbeaux le jour, rats la nuit, cloche du beffroi ; bus Musique/Ambiance/Effets dans `default_bus_layout.tres`, volumes et sons dans `audio_settings.tres` ; les pas, la mue et les grognements sont dans `character/character_sounds.gd` ; le cri du Rongeur (entendu de toute la ville, sans position, pour ne pas trahir sa cachette) part du serveur à la fin de la mue (`Carrier`, `Sfx.broadcast`), ou à la demande avec l'amélioration Cri maîtrisé (action `scream`, C)), `game/net/` (autoload `Network` : solo, hôte, serveur dédié ou client WebSocket), `game/perf/` (`GraphicsQuality` : qualité basse sur téléphone, haute ailleurs, `--quality=low` ; `RenderStats` (nœud `Perf`) : draw calls et triangles, budget dans `docs/assets.md`, scénario `perf_village.json`), `game/debug/` (mode debug de playtest : appui long d'une seconde sur l'horloge en haut au centre ou F4 ; FPS par l'addon Debug Menu, saut de phase, changement de rôle, porteur de la Mue, vitesse de la caméra auto (mémorisée sur l'appareil) ; en ligne, commandes exécutées par le serveur ; actif en build debug ou avec la fonctionnalité d'export `playtest`, présente dans les presets `Web` et `Server`). `scenes/main.gd` relie les signaux.
- `game/voice/` : vocal de proximité en ligne, web seulement. WebRTC du navigateur (`voice_web.js`, chargé par l'autoload `Voice` via `JavaScriptBridge` ; inclus à l'export par `include_filter`), maillage pair à pair (≤ 10 joueurs), signalisation relayée par le serveur Godot (`Voice._relay`), STUN publics dans `voice_settings.tres` (pas encore de TURN). `VoiceMixer` (dans `main.tscn`) règle le volume et le panoramique de chaque voix : plein à 3 m, muet à 16 m, tout le monde s'entend au conseil, les morts ne parlent qu'aux morts et entendent les vivants, le Rongeur muté est muet (son micro est coupé). Bouton Micro/Muet dans le HUD. Chrome : lecture par `<audio>` (sinon pas d'annulation d'écho), Safari/Firefox : Web Audio (gain + panoramique). Scénario `voice_proximity.json` ; test navigateur : `node tools/web_voice_check.js <page> <ws> <dossier>` (deux onglets, micro simulé, voix reçue et coupée).
- Effectif : `match/party_table.tres` (`PartyTable` de `PartySize`) choisit selon le nombre de personnages les porteurs (1 de 4 à 6, 2 dès 7 : ils se connaissent, ne s'attaquent pas et ne se voient pas muer), les rôles spéciaux, les durées jour/nuit/débat/vote, le nombre de nuits, le délai entre attaques et l'espacement des empreintes ; `main.gd` `_apply_party()` (scénario `party_size.json`).
- `game/missions/` : `MissionBoard` (nœud de `main.tscn`, logique serveur) : couvre-feu et missions secrètes de nuit. Chaque personnage a une maison (`District.homes` : point intérieur et point devant la porte, tirés de la clé `door` de `house_models.json` ; la maison dont `occupant` est son rôle si le layout la marque, sinon une maison éloignée des autres). À la tombée de la nuit, chacun est renvoyé chez lui et reçoit une mission (lieu + geste, une sur trois sombre : lanterne, puits, atelier de l'Apothicaire, porte d'un autre joueur ; points recalés sur le navmesh), signalée par une colonne de lumière visible de lui seul ; au lieu, le bouton Travailler devient le geste (`PlayerInput.mission_step`, 4 gestes espacés validés par le serveur, forme humaine seulement). À l'aube, `MissionBoard.dawn()` donne le texte du crieur (qui a échoué), annoncé et posté dans le fil du conseil (`CouncilChat.announce`). Signal `mission_completed` relié à `UpgradeBoard.reward_mission` (sceau ou indice). Les bots sortent de chez eux par la porte, font leur mission (ou l'oublient une fois sur quatre) puis rentrent. Scénarios `night_missions.json`, en ligne `net_night_missions_client/server` (en Forward+ sous lavapipe, un joueur dans une maison ralentit chaque image à ~0,5 s même sans rendu : ces scénarios tournent en `gl_compatibility`, le renderer du web). Portes des maisons (`district/house_door.gd`, une par maison, posée par `District._house()` à la clé `door`) : tout humain les ouvre et ferme (bouton Travailler quand rien d'autre n'est à portée, `PlayerInput.door_toggle`), le Rongeur casse une porte fermée en la touchant (`HouseDoor.smash(by, silent)`, fracas annoncé à 30 m), réparées chaque matin, les bots ouvrent celles qui les gênent ; scénario `house_doors.json`.
- `game/lobby/` : salle d'attente (voir Multijoueur). Scène principale `scenes/game.tscn` : `Lobby` + conteneur `Level` où la partie (`scenes/main.tscn`) est ajoutée à chaque lancement.
- Taille de l'UI : fenêtre de référence 960x540 étirée (`canvas_items`) ; l'autoload `UiScale` (`ui/ui_scale.gd`) réduit `content_scale_factor` selon la taille de la fenêtre en points (pixels / densité d'écran) pour qu'un écran d'ordinateur n'affiche pas l'UI deux fois trop grande ; facteur 1 sur téléphone et dans les scénarios en 960x540. `run_scenario.sh --resolution 1920x1080` (scénario `ui_scale.json`).
- Style de l'UI (choix du producteur, 2026-12-07) : cadres « ferronnerie » en 9-patch (`ui/frames/*.png`, générés par `tools/textures/ui_frames.py`) pour les panneaux et boutons du thème ; polices `ui/fonts/ui_font_serif.tres` (Alegreya, texte, police par défaut de `ui/u237_theme.tres`) et `ui/fonts/ui_font_title.tres` (Pirata One, variations `TitleLabel` et `HeaderLabel`), avec Open Sans et DejaVu réduite aux symboles en secours, sans repli sur les polices système (absentes sur le web). Variation `SmallButton` pour les boutons serrés (grille du conseil). Pas de surcharge de police ou de taille par nœud : passer par les variations du thème. `tools/lint.sh` lance `tools/check_glyphs.py` : tout caractère des scripts et scènes doit exister dans ces polices.
- `tools/level/check_village.py` (lancé par `tools/lint.sh`) refuse toute interpénétration entre maisons, murets, props, braseros, postes de tâches et points de téléportation des scénarios : après `tools/level/village.py`, il doit afficher « village OK ».
- `game/addons/phantom_camera/` : addon Phantom Camera v0.12 (MIT), caméra troisième personne. Code tiers : ne pas le modifier, exclu de `tools/lint.sh`.
- `game/addons/debug_menu/` : addon Debug Menu v1.2.0 de Calinou (MIT), autoload `DebugMenu` (FPS, temps de frame ; F3). Code tiers : ne pas le modifier.
- `game/addons/netfox/`, `game/addons/netfox.internals/` : addon netfox v1.49 (MIT), prédiction côté client, rollback et interpolation en ligne. Code tiers : ne pas le modifier.
- Calques de collision : 1 = décor qui bloque la caméra (maisons, murs, sol), 2 = personnages, 3 (valeur 4) = props (étals, tonneaux, caisses) qui bloquent les personnages et la vue mais pas la caméra.
- `game/scenarios/*.json` : scénarios jouables (entrées, captures, dumps, assertions).
- `tools/blender/*.py` : assets générés par script Blender (bpy), exportés en `.glb` dans `game/assets/`.
  Personnages jouables : `survivors.py` sur le squelette et les animations Quaternius UAL (CC0, `tools/blender/third_party/`),
  affichés par `character/human_visual.gd` selon `role_title` (voir `docs/assets.md`). Version haute définition en cours, rôle par rôle :
  `hero.py` (corps Quaternius UBC CC0 recalé par `ubc.py`, tenue cuite en atlas, ~2 min par personnage, lancé à part).
  Props de rue : modèles Poly Haven CC0 allégés par `street_props.py` (atlas commun, voir `docs/assets.md`) ; bric-à-brac, lanternes sur potence et boue des rues placés par `tools/level/village.py --dress` (sans déplacer les maisons), scénario `street_dressing.json`.
- `tools/run_scenario.sh` : lance le jeu (rendu logiciel sous Xvfb), écrit tout dans `out/<scenario>/`. Sans `--video`, il ne rend que les images qui précèdent chaque capture (voir « CI rapide » dans `docs/studio.md`) ; avec `--video`, toutes.
- `tools/setup_cloud.sh` : installe Godot, bpy, Xvfb, Mesa (lavapipe), ffmpeg.
- `tools/run_suite.py [noms...] [--shard K/N] [--video]` lance la batterie : chaque `game/scenarios/*.json` est découvert seul et lancé
  par `run_scenario.sh` sans option. `tools/scenario_suite.json` porte la durée mesurée et les options des entrées qui en ont besoin (`--touch-ui`, `--fps`,
  renderer, serveur dédié, plusieurs clients) ; un scénario serveur (`*_server.json`) doit y être lancé par une entrée (`--check`).
  `ci_seconds` (durée mesurée en CI) sert à répartir les parts, les plus longs d'abord ; le mettre à jour quand un scénario change beaucoup.
  `"quarantine": "#n"` sur une entrée instable : elle tourne mais son échec ne bloque plus (issue de suivi n).
- `.github/workflows/scenarios.yml` : la batterie complète en CI, en parts parallèles (matrice, `SHARDS`), Godot et l'import `.godot/` en cache,
  résumé par part dans l'onglet du run, captures et rapports dans les artefacts `scenarios-<k>`. Tourne sur chaque PR sortie du brouillon,
  après chaque fusion sur `main` (échec → issue `regression`) et à la main (`workflow_dispatch`) : le dépôt est public depuis le 2026-12-07, les minutes Actions y sont gratuites.
- `.github/workflows/web.yml` : export web (preset `Web` de `game/export_presets.cfg`) à chaque PR (artefact `web-build`) et publication sur itch.io à chaque merge sur `main`.

## Studio
Gérald est producteur/éditeur : vision, fun, direction artistique, scope, go/no-go aux jalons.
Les sessions Claude sont le studio et décident du reste. Lire avant de travailler :
- `docs/studio.md` : rôles, jalons, flux d'une tâche, Definition of Done, bugs.
- `docs/code.md` : standards GDScript et structure. `tools/lint.sh` doit passer.
- `docs/assets.md` : échelle, orientation, nommage, budgets, review d'asset.
- `docs/review.md` : checklist de review avant merge.
- `docs/vision.md` : vision et art bible, tenues par le producteur.

## Solutions éprouvées d'abord
Avant de coder une solution à un problème technique (caméra, physique, navigation, UI, shaders, réseau...),
chercher la solution existante : nœud ou fonction intégrée de Godot, docs officielles, démos `godot-demo-projects`,
addon reconnu, pattern standard de l'industrie. Il est rare d'avoir à innover. Ne coder une solution maison que si
rien d'existant ne convient, et dire pourquoi dans la PR. Exemple : collision caméra → `SpringArm3D`, pas un raycast maison.

## Règle de livraison (obligatoire)
Avant de rendre la main après tout changement de gameplay, caméra, scène, asset ou shader :
1. Si un asset Blender a changé : `python3 tools/blender/make_assets.py -- game/assets`.
2. Lancer **seulement** les scénarios qui touchent la zone modifiée (un scénario prend 1 à 3 min en rendu logiciel) :
   `tools/run_scenario.sh game/scenarios/<nom>.json --video`, ou par nom d'entrée avec ses options :
   `python3 tools/run_suite.py explore_district net_sync --video`.
   Ne pas repasser toute la batterie en local (plus d'une heure). Les scénarios de la zone touchée sont le garde-fou avant fusion ;
   la batterie complète en CI (workflow `Scenarios`) tourne quand la PR sort du brouillon.
3. Lire `out/<nom>/report.json` : `passed` doit être `true`, et `run_meta.json` doit avoir `engine_errors: 0`.
4. **Ouvrir et regarder** les PNG de `out/<nom>/` et `contact_sheet.png`. Décrire en une phrase ce qu'on voit.
   Une assertion verte ne suffit pas : vérifier cadrage, personnage visible, rien qui traverse un mur,
   pas d'écran noir, assets à la bonne échelle et orientés vers le haut.
5. `tools/lint.sh` passe.
6. Si le changement n'est couvert par aucun scénario, en ajouter un (avec au moins une assertion et une capture)
   (il est découvert seul ; l'inscrire dans `tools/scenario_suite.json` seulement s'il lui faut des options ou un serveur).
7. Dans le message de fin, joindre ou citer la capture regardée et dire ce qui n'a PAS été vérifié.

Ne jamais déclarer « ça marche » sans avoir regardé une capture de ce build.

## Scénarios
```json
{"at": 10, "do": "press", "action": "move_back"}
{"at": 60, "do": "release", "action": "move_back"}
{"at": 60, "do": "screenshot", "name": "01_x"}
{"at": 60, "do": "dump", "name": "01_x"}
{"at": 60, "do": "assert", "key": "Player.camera.body_visible", "equals": 1.0}
{"at": 60, "do": "call", "node": "Player", "method": "foo", "args": []}
{"at": 12, "do": "touch", "x": 150, "y": 400, "pressed": true}
{"at": 14, "do": "drag", "x": 150, "y": 340, "dy": -60}
{"at": 90, "do": "quit"}
```
Une clé racine `"scene": "res://...tscn"` lance le scénario sur cette scène au lieu de la scène principale.
Par défaut `run_scenario.sh` passe `--autostart=1` : la partie solo démarre sans salle d'attente (5 bots) et reste sur l'écran de fin, comme une partie unique. `"lobby": true` garde la salle d'attente
(`lobby_solo.json`). `"bots": N` fixe le nombre de bots (`camera_low_fps.json` : 0, pour qu'aucun bot ne bouscule le joueur pendant une mesure de caméra). Les chemins `node` d'un `call` partent de la partie en cours (`Main`), ou d'un chemin absolu (`/root/Game/Lobby`).
`at` est un numéro de frame (60 fps fixes, simulation déterministe via `--fixed-fps`).
Un nœud apparaît dans les dumps s'il est dans le groupe `dumpable` et expose `dump_state() -> Dictionary`.
Les assertions acceptent `equals`, `lt`, `gt` sur un chemin `Noeud.clé.sous_clé` (index numérique pour un tableau : `Player.position.2`).
Invariant vérifié à chaque image de tout scénario : aucune action ne reste enfoncée quand aucun doigt n'est posé
et que le scénario ne l'a pas `press` (échec `stuck_input` ; désactivable par la clé racine `"check_stuck_input": false`).
`{"at": 30, "do": "monkey", "frames": 900, "seed": 7, "avoid": [[x, y, w, h]]}` lance un test singe : trois doigts
tapent, maintiennent et glissent au hasard (une fois sur deux sur un bouton visible), hors des rectangles `avoid` (voir `touch_monkey.json`).
`touch` / `drag` injectent des événements tactiles (coordonnées fenêtre 960x540). Les contrôles tactiles ne s'affichent que sur écran tactile :
passer `--touch-ui` à `run_scenario.sh` pour les forcer (voir `touch_joystick.json`).
`--fps N` change la cadence simulée (ex. `--fps 24` pour un téléphone lent, voir `camera_low_fps.json` et `camera_square_orbit.json`) ; les numéros de frame suivent alors cette cadence.

## Multijoueur
- Serveur autoritaire sur WebSocket (seul transport commun natif + navigateur) avec le multijoueur haut niveau de Godot
  (`MultiplayerSpawner` pour les personnages) et l'addon **netfox** (`game/addons/netfox*`, MIT, code tiers à ne pas modifier) :
  en ligne, `Character._setup_netcode()` ajoute un `RollbackSynchronizer` (état `position`, `velocity`, `facing` ; entrées
  `PlayerInput:direction` et `gaze`) et un `TickInterpolator`. Le client prédit son propre personnage et se recale sur le
  serveur (rollback), les autres personnages sont interpolés entre deux ticks (20 Hz, `netfox/time/tickrate`). Le lissage de netfox suppose
  au moins une image par tick : sous la cadence réseau, il saute. Garder la cadence sous celle d'un téléphone lent (20 images/s),
  scénario `net_smooth_move_low_fps.json` (`--fps 20`). Les bots n'ont pas de rollback :
  le serveur les simule dans `_physics_process` et un `StateSynchronizer` envoie `position` et `facing`. Le déplacement tourne alors dans
  `_rollback_tick`, pas dans `_physics_process`. `ServerSync` (`MultiplayerSynchronizer`) ne réplique que `alive`, `frozen`, `form` et `role_title`.
  Une propriété d'état modifiée hors tick est écrasée par le rollback : passer par une méthode qui l'applique dans `_rollback_tick`
  (voir `Character.teleport()`). En solo (pair hors ligne), netfox n'est pas démarré et le code d'origine tourne tel quel.
- Modes (arguments après `--`) : `--net=server` (dédié, sans joueur local), `--net=host` (hôte qui joue), `--join=ws://hôte:8910`.
  Web : `index.html?server=wss://...` ou `server_url` de `game/net/net_settings.tres`. Serveur muet : retour en solo.
- `tools/run_net_scenario.sh a.json b.json [--video]` lance un serveur dédié headless puis un client par scénario
  (`net_mover.json` + `net_watcher.json`). `--latency 60:20` intercale `tools/latency_proxy.py` (60 ms par sens + 20 ms de gigue).
  `net_smooth_move.json` (clé `"realtime": true` : client sans rendu, horloge réelle à 60 images/s comme un téléphone) mesure
  la régularité du déplacement local (`Match.local_motion` : `speed_jitter`, `stalls`). L'horloge de netfox est l'horloge réelle :
  un client rendu doit tourner avec `--fps` proche de sa cadence réelle (`--fps 10 --renderer gl_compatibility`), sinon il se désynchronise. `run_scenario.sh --join URL` connecte un seul client
  (`net_fallback.json` se lance avec `--join` vers un port fermé).
- `node tools/web_net_check.js <url_page> <ws_url> <dossier>` : deux onglets Chromium du build web sur un serveur, captures avant/après.
- Serveur en ligne : `server/Dockerfile` (build en deux étapes : export release du preset `Server` de `game/export_presets.cfg`,
  serveur dédié sans les scénarios, modèle `linux_release.x86_64` récupéré seul par `tools/fetch_template.py` ; port lu dans `$PORT`) déployé sur Render (offre gratuite, `render.yaml`,
  région Francfort, `wss://u237-server.onrender.com`, s'endort après 15 min sans joueur). `.github/workflows/server.yml` construit l'image et la teste à chaque PR ;
  `server-online.yml` (manuel ou PR réseau) réveille le serveur Render et y connecte deux clients. Le serveur dédié cale le moteur sur la cadence netfox (`Engine.max_fps` et physique à la cadence réseau, `Network.host()`) pour tenir
  sous le plafond de 0,1 CPU de l'offre gratuite (mesuré en local : ~4 % d'un cœur à vide, ~6,5 % avec 2 joueurs). Une requête HTTP simple
  sur le serveur répond 502 (il ne parle que WebSocket) : tester avec `curl --http1.1` et les en-têtes `Upgrade` (101 attendu).
  L'API Render (`https://api.render.com/v1/...`) répond depuis le cloud Claude : la clé est injectée par le proxy, sans en-tête à fournir.
- Web : le jeu démarre en solo avec un bouton « Jouer en ligne » (`net/online_menu.tscn`) qui rejoint `server_url`, en réessayant
  jusqu'à `wake_timeout` le temps que Render se réveille. Scénario : `net_online_menu.json` (clé `"net_client": "menu"`).
- Les nœuds d'un personnage portent le même nom sur tous les pairs : `Player` pour le pair 1, `Player<id>` sinon, `Bot<n>`.
- La logique de jeu (porteur, mue, attaque, rôles, tâches, indices) ne tourne que sur le serveur. Les clients reçoivent :
  la phase et le temps (`DayNightCycle._apply_phase`, demandé par le client à sa connexion), `alive`, `form` et `role_title`
  (`ServerSync`), les annonces qui les concernent (`Match.tell()` → RPC au pair), l'état de leur HUD toutes les 0,2 s
  (`main.gd` `hud_state()` → `_receive_hud` : boutons Muer/Attaquer/Pouvoir/Travailler, tâches, étapes du mini-jeu au poste, indices trouvés) et les marques
  d'indices (`ClueBoard._place_remote`). Les actions d'un client (muer, attaquer, pouvoir) partent au serveur par RPC
  (`PlayerInput._request_action`), une étape de mini-jeu de tâche aussi (`PlayerInput.task_step`).
  Conseil : il ne tourne que sur le serveur ; le client reçoit les étapes, les bulletins (sans leur cible), le verdict et le bûcher
  (`Council._mirror_*`), la liste publique des joueurs (`Roster._apply_snapshot` : nom, vivant, rôle, jamais le camp) et vote par
  RPC (`Council.request_vote`). La fin de partie est envoyée avec les camps révélés (`main.gd` `_show_game_over`).
  Scénario : `net_vote_client.json` + `net_vote_server.json`.
- Salle d'attente (`lobby/lobby.gd`, sur le serveur, état recopié aux clients par `_apply_snapshot`) : nom choisi (mémorisé dans
  `user://profile.cfg`), rôle choisi (« Au hasard » par défaut ou un des sept rôles, chacun à un seul joueur, plus de Villageois, 7 joueurs au plus ;
  `Match._deal_roles` donne aux bots et aux « Au hasard » les rôles restants, la Mue est tirée parmi tous ; `lobby_role_choice.json`), prêt, l'hôte (premier arrivé) lance ou tous prêts → compte à rebours, bots jusqu'à `min_characters`
  (`lobby_settings.tres`), graine `base_seed + n° de partie`. La partie est une scène ajoutée sous `Level` et répliquée par `LevelSpawner`
  (schéma de la démo officielle `scene_replication`) ; fin de partie → retour en salle après `return_delay`, sans recharger.
  Invitation (`net/invite.gd`) : code de salon tiré par le serveur à l'arrivée du premier joueur (`Lobby.room_code`), bouton Inviter dans la salle d'attente : partage natif sur téléphone, sinon copie (`execCommand`, l'iframe itch n'autorise pas `clipboard-write`), lien = page itch + `?salon=CODE`. itch ne passe pas les paramètres de sa page à l'iframe, mais sa politique `no-referrer-when-downgrade` donne l'adresse complète dans `document.referrer` (Safari la réduit à l'origine : repli sur `invite_page_url` de `net_settings.tres`). Ouvert avec `?salon=` (ou `--room=`), le jeu rejoint seul `server_url`. Un seul salon par serveur (offre Render gratuite, choix du producteur). Scénario `net_invite_link.json`.
  Un joueur qui arrive en cours de partie regarde en spectateur (caméra `SpectatorCamera`) et joue la suivante.
  Un RPC part tout de suite alors que l'apparition d'un nœud par `MultiplayerSpawner` part au prochain `poll()` : le serveur attend
  donc une image avant `Match.begin()` et `DayNightCycle.start()` (`main.gd`), sinon les RPC visent une partie que le client n'a pas.
  `run_net_scenario.sh` lance le serveur avec `--autostart=N` (N clients sans `"lobby"` ni `"join_delay_s"`) ; `"lobby": true` sur un client
  désactive le démarrage auto, `"join_delay_s"` retarde un client (`net_lobby_a/b/spectator.json` + `net_lobby_server.json`).
- `run_net_scenario.sh --server-scenario s.json` fait aussi jouer un scénario au serveur dédié (sans captures). Étapes
  `{"do": "wait_until", "key": ..., "equals"/"gt"/"lt": ..., "timeout_s": N}` (attend une condition, horloge réelle) et
  `{"do": "wait", "seconds": N}` pour synchroniser serveur et client (`net_sync_client.json` + `net_sync_server.json`).

## Version web / téléphone
- Le web n'a que le renderer Compatibility (OpenGL) : le rendu diffère de Forward+ (couleurs, ombres). Vérifier un changement visuel avec
  `--renderer gl_compatibility` aussi.
- Export local : `godot --headless --path game --export-release Web ../build/web/index.html` (templates web dans
  `~/.local/share/godot/export_templates/4.7.1.stable/`). Build sans threads : pas besoin de SharedArrayBuffer.
- Taille : itch.io refuse tout fichier de plus de 200 Mo. Le preset `Web` n'exporte que les textures mobiles (ETC2/ASTC, `vram_texture_compression/for_desktop=false`) ;
  un navigateur de bureau sans ETC2 affiche alors les textures en noir (à régler, #137). `web.yml` échoue si `index.pck` dépasse 150 Mo.

## Limites connues
- Pas de GPU : rendu Vulkan logiciel (lavapipe) ou OpenGL (llvmpipe). ~10-30 fps réels, `--write-movie` ~6 % du temps réel.
- `--headless` ne rend rien : toujours passer par `run_scenario.sh` (Xvfb) pour les captures.
- Pas de sortie audio (driver Dummy) : le son se vérifie par les dumps (`Sfx.played`, `Soundscape`, `steps`/`growls` des personnages).
  Avec `--video`, le moteur mixe quand même la piste : `out/<scénario>/audio.wav`, muxée dans `run.mp4` (scénario `sound_phases.json`).
  En mode vidéo, le moteur garde les lectures audio à la sortie (« N resources still in use at exit ») : `run_scenario.sh` ignore cette seule ligne avec `--video`.
  Web : Godot reprend l'AudioContext à la première entrée (tap, clic, touche), rien à coder ; lecture en mode Sample (pas d'effets de bus).
