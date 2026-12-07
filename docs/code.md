# Standards de code

## Référence
- Style : [guide de style GDScript officiel](https://docs.godotengine.org/en/4.7/tutorials/scripting/gdscript/gdscript_styleguide.html).
- Organisation : [Project organization](https://docs.godotengine.org/en/4.7/tutorials/best_practices/project_organization.html)
  et les [best practices](https://docs.godotengine.org/en/4.7/tutorials/best_practices/index.html) de la doc Godot.
- Outil : [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) (`gdformat`, `gdlint`), lancé par `tools/lint.sh`.

`tools/lint.sh` doit passer avant toute PR. `tools/lint.sh --fix` reformate.

## Règles
- **Typage statique** partout : `var speed: float`, `:=` quand le type est évident, retours typés.
- **Nommage** (guide officiel) : fichiers et dossiers en `snake_case`, classes et nœuds en `PascalCase`,
  fonctions et variables en `snake_case`, constantes en `CONSTANT_CASE`, signaux au passé (`door_opened`).
- **Ordre dans un script** : `class_name`, `extends`, signaux, enums, constantes, `@export`, variables,
  `@onready`, fonctions virtuelles (`_ready`...), fonctions publiques, fonctions privées (`_prefixe`).
- **Scènes autonomes** : une scène fonctionne seule, sans dépendre de son parent.
  Communication : appels vers le bas, signaux vers le haut ([doc](https://docs.godotengine.org/en/4.7/tutorials/best_practices/scene_organization.html)).
- **Autoloads** réservés aux services vraiment globaux. Pas d'état de gameplay global par facilité.
- **Données dans des `Resource`** (`.tres`) plutôt qu'en dur dans le code quand un designer voudrait les régler.
- **Pas de nombre magique** de gameplay dans le code : `const` nommée ou `@export`.
- **Intégré d'abord** (voir `CLAUDE.md`) : nœud ou API Godot avant code maison.
- **Testable** : tout nœud de gameplay important est `dumpable` et expose `dump_state()`.
- **Entrées tenues** : un contrôle qui appelle `Input.action_press()` relâche l'action quand il est caché,
  désactivé ou libéré, pas seulement sur `button_up` (un `Button` caché sous le doigt n'émet jamais `button_up`).
  Le harness échoue tout scénario où une action reste enfoncée sans doigt ni `press` du scénario (`stuck_input`).
- **Pas de code mort ni de commentaire qui paraphrase le code.** Le pourquoi va dans la PR.

## Structure du projet

Organisation par fonctionnalité, comme le recommande la doc Godot : les scènes, scripts et ressources
d'une même chose vivent ensemble.

```
game/
  assets/        modèles .glb générés par tools/blender (ne pas éditer à la main)
  scenes/        scènes de niveau et scènes racines
  scripts/       scripts partagés et autoloads (harness.gd)
  <feature>/     ex. player/ : player.tscn, player.gd, player_stats.tres
  scenarios/     scénarios du harness
```

Les fichiers existants dans `scenes/` et `scripts/` migreront vers des dossiers par fonctionnalité
quand ils seront retouchés.

## Git
- Une branche et une PR par tâche, merge en squash.
- Messages de commit en français, à l'impératif, une ligne de titre (< 72 caractères) puis le pourquoi.
- Jamais de push direct sur `main`.
