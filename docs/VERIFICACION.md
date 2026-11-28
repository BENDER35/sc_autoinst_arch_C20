# Verificación del espejo bidireccional

Registro de comprobaciones del mirror automático GitHub ↔ GitLab.

## Comprobación 1 — GitHub → GitLab

- Commit de prueba enviado **solo a GitHub**: `docs/VERIFICACION.md`.
- Workflow: `.github/workflows/mirror.yml` → `Mirror a GitLab`.
- Resultado esperado: el commit aparece en GitLab con mensaje `chore(mirror): sincronización desde GitHub [skip mirror]`.

## Comprobación 2 — GitLab → GitHub

- Commit de prueba enviado **solo a GitLab**: segunda sección de este archivo.
- Pipeline: `.gitlab-ci.yml` → `mirror_to_github`.
- Resultado esperado: el commit aparece en GitHub con mensaje `chore(mirror): sincronización desde GitLab [skip mirror]`.

## Comprobación 3 — No bucle

- Un commit con `[skip mirror]` no debe disparar el workflow ni la pipeline inversa.
- `scripts/mirror.sh` compara árboles con `diff -qr --exclude=.git`: si no hay diferencias, no crea commit.

## Estado

| Dirección | Estado |
|---|---|
| GitHub → GitLab | verificado: commit `3a4af3fb` en GitLab (workflow correcto) |
| GitLab → GitHub | verificado: commit `e869f531` en GitHub (pipeline correcta) |
| Anti-bucle | verificado: el workflow del commit `[skip mirror]` quedó `skipped` y GitLab no creó pipeline inversa |

Detalles:

- Workflow GitHub: https://github.com/BENDER35/sc_autoinst_arch_C20/actions/runs/46111962062
- Pipeline GitLab: https://gitlab.com/BENDER_5000/sc_autoinst_arch_C20/-/pipelines/3125905489
- El YAML de GitLab se validó con `glab ci lint` (correcto tras entrecomillar `MIRROR_MESSAGE`).
- Nota: los primeros pipeline/workflow fallaron porque los secretos se crearon después del push inicial; al repetir el push con los secretos ya presentes, todo pasó.
