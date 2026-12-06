# U237

U237 : jeu 3D indé. Boucle de retour pour un agent de code sur un jeu Godot 4 : lancer le jeu, jouer un scénario scripté,
lire l'état interne en JSON, regarder les captures et une planche contact de la vidéo.

```bash
sudo tools/setup_cloud.sh
python3 tools/blender/make_assets.py -- game/assets
tools/run_scenario.sh game/scenarios/walk_back_to_wall.json --video
```

Sorties dans `out/walk_back_to_wall/` : `report.json`, `*.json` (dumps), `*.png`, `contact_sheet.png`, `run.mp4`.
Voir `CLAUDE.md` pour la règle de livraison de l'agent, `docs/` pour l'organisation du studio, et `proof/` pour un exemple avant/après.
