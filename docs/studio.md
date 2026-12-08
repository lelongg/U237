# Organisation du studio

U237 est fait par un studio d'agents IA et un producteur/éditeur humain (Gérald).
Le modèle s'inspire des studios indé : un producteur qui tient la vision et le scope,
une équipe qui livre par petits incréments jouables, des jalons avec critères de sortie.

## Rôles

| Rôle | Qui | Responsabilités |
|---|---|---|
| Producteur / éditeur | Gérald | Vision, fun, direction artistique, scope, priorités, go/no-go aux jalons |
| Direction de studio | Session coordinateur | Découpe le travail, ouvre les threads, relit et merge les PR, tient le backlog |
| Équipe | Threads (une tâche = un thread = une branche = une PR) | Implémente, teste par scénario, regarde les captures, documente |

### Ce que décide le producteur
- Les piliers du jeu et la direction artistique (`docs/vision.md`).
- Ce qui est fun ou pas, après playtest. Le studio propose, Gérald tranche.
- Ajout ou retrait d'une fonctionnalité du scope d'un jalon.
- Passage d'un jalon au suivant (go/no-go).
- Tout ce qui sort du projet : publication, communication, dépenses.

### Ce que le studio décide seul
- Architecture, choix techniques, outillage, refactoring.
- Découpage en tâches et ordre d'exécution à l'intérieur d'un jalon.
- Merge des PR qui respectent la Definition of Done.
- Corrections de bugs, performance, qualité des assets dans le cadre de l'art bible.

En cas de doute : si le choix change ce que le joueur voit ou ressent de façon durable,
on le présente au producteur avec une recommandation. Sinon on décide et on l'écrit dans la PR.

## Jalons

Phases classiques de production (préproduction, prototype, vertical slice, alpha, beta, release),
réduites à leurs critères de sortie. Chaque jalon est un Milestone GitHub dont la description liste les critères ; ses issues y sont rattachées.

| Jalon | Question à laquelle il répond | Critères de sortie |
|---|---|---|
| Prototype | La boucle de jeu principale est-elle fun ? | Boucle jouable en gris (greybox), 2 à 5 min, playtestée par le producteur |
| Vertical slice | Le jeu fini ressemblera-t-il à ça ? | Une tranche courte à qualité finale : art, son, UI, perf cible sur téléphone |
| Alpha | Tout le contenu est-il là ? | Toutes les fonctionnalités présentes (feature complete), qualité provisoire acceptée |
| Beta | Est-ce stable et poli ? | Contenu gelé (content lock), zéro bug S1/S2 ouvert, seulement polish et correctifs |
| Release | Peut-on publier ? | Go du producteur sur un build candidat |

Règles :
- On ne passe pas un jalon sans go explicite du producteur sur un build jouable.
- Le prototype peut être jeté : on le code vite, mais en respectant `docs/code.md`.
- Après l'alpha, toute nouvelle fonctionnalité passe par le producteur.

## Flux d'une tâche

1. **Backlog** : une issue GitHub par tâche (template `task` ou `bug`), étiquetée `type:*` et `P0`-`P2` (plus `S1`-`S4` pour un bug).
   Une tâche tient en une PR relisible (viser moins de ~400 lignes de diff hors assets générés).
2. **Thread** : le coordinateur ouvre un thread par tâche. Branche dédiée, PR en brouillon dès le premier push.
3. **Livraison** : le thread applique la règle de livraison de `CLAUDE.md` : il ne lance en local que les scénarios
   de la zone touchée et regarde leurs captures, puis sort la PR du brouillon.
   La batterie complète en CI (workflow `Scenarios`) tourne quand la PR sort du brouillon ; il faut qu'elle soit verte pour fusionner.
   Elle tourne aussi après chaque fusion sur `main` : si elle rougit, une issue `regression` (P0) est ouverte, puis close au premier passage vert.
4. **Review** : relecture avec `docs/review.md`. Merge en squash quand la Definition of Done est remplie et que les checks lancés sont verts.
5. **Clôture** : l'issue est fermée par la PR (`Closes #n`).

Les tâches bloquées sur une décision du producteur portent le label `needs:producer`
et la question est posée une seule fois, avec une recommandation.

## Definition of Done

Une PR est mergeable quand :
- le scénario qui couvre la zone passe (`passed: true`, `engine_errors: 0`), et une capture a été regardée ;
- un nouveau comportement a un scénario avec au moins une assertion ;
- `tools/lint.sh` passe ;
- les checks de la PR sont verts ;
- les assets respectent `docs/assets.md` ;
- la PR dit ce qui a été vérifié et ce qui ne l'a pas été ;
- la doc touchée est à jour (CLAUDE.md, docs/).

## Cadence

- **En continu** : `main` doit toujours se lancer et passer tous les scénarios ; chaque PR passe les scénarios de sa zone, et la batterie complète en CI (PR prête et après fusion).

## CI rapide

- **Sur une PR** : le lot de base (`smoke` de `tools/affected_areas.json`) et les scénarios des zones touchées, sur 3 runners
  (`run_suite.py --affected origin/main --list` montre la sélection). Une zone se déclare par préfixe de chemin ; toucher au harness,
  à `project.godot` ou aux scripts de lancement relance toute la batterie. Le build web et l'image serveur ne tournent que si leurs fichiers changent.
- **Après fusion** : la batterie complète sur 8 runners, seulement pour le dernier commit de main (les passages plus anciens sont annulés).

La barrière de fusion doit rester sous ~10 min. Ce qui la tient :
- **Rendu clairsemé** : sans `--video`, `run_scenario.sh` ne rend que les 10 images qui précèdent chaque capture
  (`RenderingServer.render_loop_enabled`, `--sparse-render`) ; le reste de la simulation tourne sans rendu, 5 à 6 fois plus vite.
  Un scénario qui mesure le rendu à chaque image (draw calls, préchauffage des shaders) porte `"render_every_frame": true`.
  Les clients en ligne gardent la cadence réelle (`--pace-fps`, le harness attend entre deux images). `SPARSE_RENDER=0` rend tout.
  Avec `--video` tout est rendu : c'est ce que les threads regardent avant de livrer.
  En Forward+ (Vulkan), le moteur rend quand même chaque image où des ressources GPU attendent d'être envoyées
  (`has_pending_resources_for_processing` dans `Main::iteration`) : un `_draw` 2D qui trace des polygones à chaque image (mini-jeux)
  y suffit, et le scénario redevient 10 fois plus lent. Ces scénarios tournent en `--renderer gl_compatibility` (le renderer du web)
  dans `tools/scenario_suite.json`.
- **Quarantaine** : un scénario instable qui rougit les PR sans lien avec lui reçoit `"quarantine": "#issue"` dans
  `tools/scenario_suite.json`. Il tourne toujours et apparaît en ⚠️ dans le résumé du run, sans faire échouer la part.
  L'issue reste ouverte jusqu'au correctif, qui retire la clé.
- **Parts** : `ci_seconds` répartit la batterie ; le mettre à jour quand un scénario change beaucoup.
  Peu de parts plutôt que beaucoup : les runners du compte sont partagés entre toutes les PR ouvertes.
- **Build de playtest** : à chaque incrément jouable significatif, et au moins à chaque fin de jalon,
  le studio publie un build testable sur téléphone et poste au producteur : ce qui a changé,
  quoi tester, 2 ou 3 questions précises (« le saut est-il trop flottant ? »).
- **Retour de playtest** : chaque retour du producteur devient une ou plusieurs issues.
- **Fin de jalon** : courte rétrospective dans la description du Milestone (à garder, à arrêter, à essayer).

## Bugs

Suivi dans GitHub Issues, template `bug`. Sévérité :

| Sévérité | Définition | Traitement |
|---|---|---|
| S1 bloquant | Crash, freeze, perte de progression, jeu non lançable | Avant toute autre tâche |
| S2 majeur | Fonctionnalité cassée, contournement possible | Dans le jalon en cours |
| S3 mineur | Défaut visible sans gêne au jeu | Quand la zone est retouchée |
| S4 cosmétique | Polish | Beta |

Un bug corrigé doit avoir un scénario qui le reproduit et passe après le correctif :
c'est notre test de non-régression.
