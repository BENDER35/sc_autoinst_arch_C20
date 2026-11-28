#!/usr/bin/env bash
# generate-inventory.sh — regenera el inventario en otra máquina Debian/Ubuntu.
# Los archivos se escriben en el directorio donde se ejecuta el script.
set -euo pipefail

out="${1:-.}"
mkdir -p "$out"

dump() { # nombre comando...
  local name="$1"; shift
  if command -v "$1" >/dev/null 2>&1; then
    "$@" 2>/dev/null | sort -u >"$out/$name.txt" || true
  else
    : >"$out/$name.txt"
  fi
  printf '  %-24s %s líneas\n' "$name.txt" "$(wc -l <"$out/$name.txt")"
}

echo "Generando inventario en $out ..."
dump apt-manual      apt-mark showmanual
dump flatpak-apps    flatpak list --app --columns=application
dump snap-apps       bash -c "snap list 2>/dev/null | tail -n +2 | awk '{print \$1}'"
dump brew-leaves     brew leaves
dump pipx-apps       bash -c "pipx list --short 2>/dev/null | awk '{print \$1}'"
dump cargo-bins      bash -c "ls -1 \"\$HOME/.cargo/bin\" 2>/dev/null | grep -vE '^(cargo|rustc|rustup|rustdoc|rustfmt|cargo-clippy|cargo-fmt|clippy-driver|cargo-miri|rls|rust-analyzer|rust-gdb|rust-gdbgui|rust-lldb|cargo-install-update-config)\$'"

{
  printf '{\n  "generado": "%s",\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf '  "sistema": "%s",\n' "$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-desconocido}")"
  printf '  "escritorio": "%s",\n' "${XDG_CURRENT_DESKTOP:-desconocido}"
  printf '  "recuento": {\n'
  first=1
  for f in apt-manual flatpak-apps snap-apps brew-leaves pipx-apps cargo-bins; do
    (( first )) || printf ',\n'; first=0
    printf '    "%s": %s' "$f" "$(wc -l <"$out/$f.txt")"
  done
  printf '\n  }\n}\n'
} >"$out/summary.json"

echo "Resumen: $out/summary.json"
