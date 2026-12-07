# Review de PR

Inspirée des [pratiques de code review de Google](https://google.github.io/eng-practices/review/) :
on merge dès que la PR améliore l'état du projet, sans attendre la perfection.

## Qui relit
- Le coordinateur relit chaque PR de thread avant de la merger.
- Pour un changement risqué (architecture, harness, physique, perf), relecture indépendante
  par une session neuve avec `/code-review` en plus.
- Le producteur relit uniquement ce qui porte `needs:producer` (fun, DA, scope).

## Checklist
**Fonctionnel**
- [ ] La PR fait ce que dit l'issue, rien de plus.
- [ ] Scénarios de la zone lancés en local, `passed: true`, `engine_errors: 0`.
- [ ] CI verte : `scenarios-ok` (batterie complète) et les autres checks.
- [ ] Capture regardée et décrite ; cadrage, personnage visible, rien ne traverse, pas d'écran noir.
- [ ] Nouveau comportement ou bug corrigé couvert par un scénario avec assertion.

**Code** (`docs/code.md`)
- [ ] `tools/lint.sh` passe.
- [ ] Solution intégrée ou éprouvée utilisée, sinon justification dans la PR.
- [ ] Typage statique, pas de nombre magique, scène autonome.
- [ ] Rien de plus complexe que nécessaire.

**Assets** (`docs/assets.md`)
- [ ] Échelle, orientation, origine, collision, budget, nommage.

**Livraison**
- [ ] La PR dit ce qui n'a pas été vérifié.
- [ ] Docs à jour.
