#!/usr/bin/env bash
# mirror.sh — sincroniza el contenido de un repositorio a otro sin bucles infinitos.
#
# Uso:
#   MIRROR_SOURCE=<dir|url> MIRROR_TARGET=<url> scripts/mirror.sh [rama]
#
# También acepta argumentos posicionales:
#   scripts/mirror.sh <origen> <destino> [rama]
#
# El destino puede ser una URL HTTPS con token o una URL SSH con deploy key.
# La url del destino NUNCA se imprime.

set -Eeuo pipefail
IFS=$'\n\t'

if [[ -n "${MIRROR_SOURCE:-}" ]]; then
  # En CI se usan variables de entorno y el primer argumento es la rama.
  SOURCE="$MIRROR_SOURCE"
  TARGET="${MIRROR_TARGET:-}"
  BRANCH="${1:-${MIRROR_BRANCH:-main}}"
else
  SOURCE="${1:-}"
  TARGET="${2:-${MIRROR_TARGET:-}}"
  BRANCH="${3:-${MIRROR_BRANCH:-main}}"
fi

die() { printf '[mirror:ERROR] %s\n' "$*" >&2; exit 1; }
log() { printf '[mirror] %s\n' "$*"; }

[[ -n "$SOURCE" ]] || die "Falta el origen (MIRROR_SOURCE)"
[[ -n "$TARGET" ]] || die "Falta el destino (MIRROR_TARGET)"
command -v git >/dev/null || die "git no está instalado"
command -v diff >/dev/null || die "diff no está instalado"
command -v tar >/dev/null || die "tar no está instalado"

if [[ -n "${SSH_KEY_FILE:-}" ]]; then
  [[ -f "$SSH_KEY_FILE" ]] || die "No existe la clave SSH: $SSH_KEY_FILE"
  chmod 600 "$SSH_KEY_FILE"
  export GIT_SSH_COMMAND="ssh -i $SSH_KEY_FILE -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/mirror.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# 1. Obtener el árbol de origen (sin .git).
mkdir -p "$WORK/src" "$WORK/dst"
if [[ -d "$SOURCE" ]]; then
  log "Origen local: $SOURCE"
  tar -C "$SOURCE" --exclude=.git -cf - . | tar -C "$WORK/src" -xf -
else
  log "Clonando origen remoto..."
  git clone --quiet --depth 1 --branch "$BRANCH" "$SOURCE" "$WORK/clone" || die "No se pudo clonar el origen"
  tar -C "$WORK/clone" --exclude=.git -cf - . | tar -C "$WORK/src" -xf -
  rm -rf "$WORK/clone"
fi
rm -rf "$WORK/src/.git"

# 2. Obtener el destino.
log "Clonando destino (rama $BRANCH)..."
if ! git clone --quiet --depth 1 --branch "$BRANCH" "$TARGET" "$WORK/dst" 2>"$WORK/clone.err"; then
  # Repositorio vacío o rama aún no creada.
  if git ls-remote --heads "$TARGET" 2>/dev/null | grep -q "refs/heads/$BRANCH"; then
    cat "$WORK/clone.err" >&2
    die "No se pudo clonar el destino"
  fi
  rm -rf "$WORK/dst"
  git init --quiet -b "$BRANCH" "$WORK/dst"
  git -C "$WORK/dst" remote add origin "$TARGET"
  log "Destino vacío: inicializando rama $BRANCH"
fi

# 3. Comparar. Si es idéntico, no hacemos nada: esto corta el bucle de espejo.
if diff -qr --exclude=.git "$WORK/src" "$WORK/dst" >/dev/null 2>&1; then
  log "Sin diferencias: repositorios ya sincronizados."
  exit 0
fi

# 4. Reemplazar el árbol de destino por el de origen (y confirmar que hay cambios).
#    Se conserva .git para no perder el historial del destino.
find "$WORK/dst" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
tar -C "$WORK/src" --exclude=.git -cf - . | tar -C "$WORK/dst" -xf -

git -C "$WORK/dst" config user.name "mirror-bot"
git -C "$WORK/dst" config user.email "mirror-bot@users.noreply.github.com"
git -C "$WORK/dst" add -A
if git -C "$WORK/dst" diff --cached --quiet; then
  log "Los archivos eran iguales tras normalizar: nada que hacer."
  exit 0
fi

MSG="${MIRROR_MESSAGE:-chore(mirror): sincronización automática [skip mirror]}"
git -C "$WORK/dst" commit -q -m "$MSG"
log "Push de 1 commit a la rama $BRANCH..."
git -C "$WORK/dst" push --quiet origin "HEAD:$BRANCH" || die "Falló el push al destino"
log "Sincronización completada."
