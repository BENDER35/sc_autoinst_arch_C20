#!/usr/bin/env bash
# arch-autoinstall.sh — reinstala en Arch Linux / Manjaro el software inventariado
# en otro equipo (Debian/Ubuntu + Snap + Flatpak + Brew + pipx + Cargo).
#
# No formatea ni borra nada: solo detecta discos, calcula un plan y, si el usuario
# lo confirma, instala paquetes con pacman / AUR / Flatpak / pipx / Cargo.
#
# Licencia: MIT. Autor: BENDER35.

set -Eeuo pipefail
IFS=$'\n\t'

readonly VERSION="1.0.0"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CATALOG="${CATALOG:-$SCRIPT_DIR/catalog/apps.tsv}"
ROOT=""
PROFILE="user"
MIN_FREE_GB=5
DRY_RUN=0
ASSUME_YES=0
PLAN_ONLY=0
WITH_AUR=1
WITH_FLATPAK=1
WITH_PIPX=0
WITH_CARGO=0
BOOTSTRAP=0
VERBOSE=0
REPORT=""
LOGFILE="${LOGFILE:-./arch-autoinstall.log}"
AUR_HELPER=""

declare -a PLAN_ROWS=()        # status|source|id|target|est_mb|category|reason
declare -A SEEN=()             # evita duplicados
declare -A PKG_CACHE=()        # cache de pacman -Si

c_reset=$'\033[0m'; c_red=$'\033[31m'; c_green=$'\033[32m'; c_yellow=$'\033[33m'; c_blue=$'\033[34m'; c_bold=$'\033[1m'
[[ -t 1 ]] || { c_reset=""; c_red=""; c_green=""; c_yellow=""; c_blue=""; c_bold=""; }

log()   { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$LOGFILE" 2>/dev/null || printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }
info()  { printf '%s[*]%s %s\n' "$c_blue" "$c_reset" "$*"; }
ok()    { printf '%s[OK]%s %s\n' "$c_green" "$c_reset" "$*"; }
warn()  { printf '%s[AVISO]%s %s\n' "$c_yellow" "$c_reset" "$*" >&2; }
error() { printf '%s[ERROR]%s %s\n' "$c_red" "$c_reset" "$*" >&2; }
die()   { error "$*"; exit 1; }
verbose() { (( VERBOSE )) && printf '    %s\n' "$*"; }

usage() {
  cat <<'EOF'
Uso: arch-autoinstall.sh [opciones]

Opciones:
  --root DIR            Instalar/enviar el plan a un sistema Arch montado en DIR
                        (por ejemplo /mnt). Requiere DIR/bin/bash.
  --profile NOMBRE      core | user (por defecto) | full | games
  --min-free-gb N       Reservar al menos N GB libres (por defecto 5).
  --dry-run             No instalar nada: simula las órdenes.
  --plan-only           Solo mostrar/guardar el plan, sin preguntar ni instalar.
  --yes                 No pedir confirmación (para automatización).
  --no-aur              No usar paquetes AUR.
  --no-flatpak          No instalar Flatpaks.
  --with-pipx           Instalar también las herramientas Python (pipx).
  --with-cargo          Instalar también las herramientas Rust (cargo install).
  --bootstrap            Con --root: ejecutar pacstrap(base, kernel, git, base-devel)
                         antes de instalar. Necesita --yes.
  --report ARCHIVO      Guardar el plan en JSON.
  --catalog ARCHIVO     Usar otro catálogo TSV.
  --verbose             Más detalle.
  -h, --help            Ayuda.
  -V, --version         Versión.

Ejemplos:
  sudo ./arch-autoinstall.sh --dry-run --report plan.json
  sudo ./arch-autoinstall.sh --profile user --yes
  sudo ./arch-autoinstall.sh --root /mnt --bootstrap --yes
EOF
}

# ---------------------------------------------------------------------------
# Argumentos
# ---------------------------------------------------------------------------
while (( $# )); do
  case "$1" in
    --root)        ROOT="${2:?falta valor para --root}"; shift 2 ;;
    --profile)     PROFILE="${2:?falta valor para --profile}"; shift 2 ;;
    --min-free-gb) MIN_FREE_GB="${2:?falta valor para --min-free-gb}"; shift 2 ;;
    --dry-run)     DRY_RUN=1; shift ;;
    --plan-only)   PLAN_ONLY=1; shift ;;
    --yes|-y)      ASSUME_YES=1; shift ;;
    --no-aur)      WITH_AUR=0; shift ;;
    --no-flatpak)  WITH_FLATPAK=0; shift ;;
    --with-pipx)   WITH_PIPX=1; shift ;;
    --with-cargo)  WITH_CARGO=1; shift ;;
    --bootstrap)   BOOTSTRAP=1; shift ;;
    --report)      REPORT="${2:?falta valor para --report}"; shift 2 ;;
    --catalog)     CATALOG="${2:?falta valor para --catalog}"; shift 2 ;;
    --verbose|-v)  VERBOSE=1; shift ;;
    -h|--help)     usage; exit 0 ;;
    -V|--version)  printf 'arch-autoinstall %s\n' "$VERSION"; exit 0 ;;
    *) die "Opción desconocida: $1 (usa --help)" ;;
  esac
done

[[ -f "$CATALOG" ]] || die "No se encontró el catálogo: $CATALOG"
case "$PROFILE" in core|user|full|games) ;; *) die "Perfil inválido: $PROFILE" ;; esac
[[ "$MIN_FREE_GB" =~ ^[0-9]+$ ]] || die "--min-free-gb debe ser un entero"

max_priority() { case "$PROFILE" in core) echo 0 ;; user) echo 2 ;; *) echo 3 ;; esac; }
MAX_PRIORITY="$(max_priority)"

# Ejecuta una orden en el sistema de destino (chroot si --root, sudo si hace falta).
run_priv() {
  if [[ -n "$ROOT" ]]; then
    arch-chroot "$ROOT" "$@"
  elif (( EUID == 0 )); then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    die "Se necesitan privilegios de root (sudo no disponible)"
  fi
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/\\t}"; s="${s//$'\r'/\\r}"
  printf '%s' "$s"
}

# ---------------------------------------------------------------------------
# 1. Entorno: distro, escritorio, gestores
# ---------------------------------------------------------------------------
detect_environment() {
  local pretty="desconocida" id="unknown"
  if [[ -r /etc/os-release ]]; then
    # Se parsea en lugar de hacer 'source' para no colisionar con VERSION u otras variables.
    pretty="$(sed -n 's/^PRETTY_NAME="\([^"]*\)".*/\1/p' /etc/os-release | head -1)"
    id="$(sed -n 's/^ID=\([^"[:space:]]*\).*/\1/p' /etc/os-release | head -1)"
    [[ -n "$pretty" ]] || pretty="desconocida"
    [[ -n "$id" ]] || id="unknown"
  fi
  OS_PRETTY="$pretty"; OS_ID="$id"

  local de="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"
  if [[ -z "$de" ]]; then
    for p in gnome-shell plasmashell xfce4-session lxsession lxqt-session mate-session \
             cinnamon openbox i3 sway hyprland wayfire labwc; do
      if pgrep -x "$p" >/dev/null 2>&1; then de="$p"; break; fi
    done
  fi
  DESKTOP_DETECTED="${de:-ninguno/no detectado}"

  if [[ -n "$ROOT" ]]; then
    [[ -d "$ROOT" ]] || die "El directorio --root no existe: $ROOT"
    [[ -x "$ROOT/bin/bash" ]] && [[ -x "$ROOT/usr/bin/pacman" ]] || \
      die "$ROOT no parece un sistema Arch (falta /bin/bash o /usr/bin/pacman). Usa --bootstrap."
    PACMAN_AVAILABLE=1
  elif command -v pacman >/dev/null 2>&1; then
    PACMAN_AVAILABLE=1
  else
    PACMAN_AVAILABLE=0
  fi

  AUR_HELPER=""
  if (( PACMAN_AVAILABLE )); then
    local h
    for h in yay paru trizen pikaur; do
      if run_priv "$h" --version >/dev/null 2>&1; then AUR_HELPER="$h"; break; fi
    done
  fi

  FLATPAK_AVAILABLE=0
  if (( WITH_FLATPAK )); then
    if [[ -n "$ROOT" ]]; then
      run_priv flatpak --version >/dev/null 2>&1 && FLATPAK_AVAILABLE=1
    elif command -v flatpak >/dev/null 2>&1; then
      FLATPAK_AVAILABLE=1
    fi
  fi
}

# ---------------------------------------------------------------------------
# 2. Discos: particiones, tamaño y espacio libre
# ---------------------------------------------------------------------------
detect_disks() {
  local base="/"; [[ -n "$ROOT" ]] && base="$ROOT"

  echo
  printf '%s%s%s\n' "$c_bold" "== Disco y particiones ==" "$c_reset"
  if command -v lsblk >/dev/null 2>&1; then
    lsblk -rn -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT 2>/dev/null | \
      awk '$3=="disk" || $3=="part" { printf "  %-12s %10s  %-5s %-8s %s\n", $1, $2, $3, ($4==""?"?":$4), ($5==""?"-":$5) }' || true
  else
    warn "lsblk no disponible; no se pueden enumerar las particiones"
  fi

  ROOT_DEVICE="$(findmnt -rn -o SOURCE -T "$base" 2>/dev/null | head -1)"
  [[ -z "$ROOT_DEVICE" ]] && ROOT_DEVICE="$(df -P "$base" 2>/dev/null | awk 'NR==2{print $1}')"

  local size_b used_b free_b pct target
  IFS=' ' read -r size_b used_b free_b pct target < <(df -B1 --output=size,used,avail,pcent,target "$base" 2>/dev/null | awk 'NR==2')
  [[ -z "${size_b:-}" ]] && die "No se pudo consultar el espacio libre de $base"

  DISK_SIZE_B="$size_b"; DISK_USED_B="$used_b"; DISK_FREE_B="$free_b"; DISK_PCT="$pct"; DISK_TARGET="$target"
  DISK_SIZE_GB="$(awk -v b="$size_b" 'BEGIN{printf "%.1f", b/1073741824}')"
  DISK_USED_GB="$(awk -v b="$used_b" 'BEGIN{printf "%.1f", b/1073741824}')"
  DISK_FREE_GB="$(awk -v b="$free_b" 'BEGIN{printf "%.1f", b/1073741824}')"

  printf '  Destino: %s (%s)\n' "$base" "${ROOT_DEVICE:-desconocido}"
  printf '  Partición/montaje: %s GB  |  usados: %s GB  |  libres: %s GB  (%s)\n' \
    "$DISK_SIZE_GB" "$DISK_USED_GB" "$DISK_FREE_GB" "$DISK_PCT"
  BUDGET_MB="$(awk -v f="$DISK_FREE_B" -v r="$MIN_FREE_GB" 'BEGIN{printf "%d", f/1048576 - r*1024}')"
  if (( BUDGET_MB <= 0 )); then
    warn "Solo quedan $DISK_FREE_GB GB libres y se pidieron reservar $MIN_FREE_GB GB. El plan quedará vacío."
    BUDGET_MB=0
  fi
}

# ---------------------------------------------------------------------------
# 3. Catálogo y plan
# ---------------------------------------------------------------------------
pkg_available() {
  local pkg="$1"
  local key="p:$pkg"
  [[ -n "${PKG_CACHE[$key]+x}" ]] && { [[ "${PKG_CACHE[$key]}" == 1 ]]; return $?; }
  local res=0
  if (( PACMAN_AVAILABLE )); then
    if run_priv pacman -Qi "$pkg" >/dev/null 2>&1; then
      res=2                       # ya instalado
    elif ! run_priv pacman -Si "$pkg" >/dev/null 2>&1; then
      res=1                       # no existe en los repositorios
    fi
  fi
  PKG_CACHE[$key]="$res"
  [[ "$res" != 1 ]]
}

aur_available() {
  local pkg="$1"
  local key="a:$pkg"
  [[ -n "${PKG_CACHE[$key]+x}" ]] && { [[ "${PKG_CACHE[$key]}" == 0 ]]; return $?; }
  local res=1
  if [[ -n "$AUR_HELPER" ]] && [[ "$WITH_AUR" == 1 ]]; then
    run_priv "$AUR_HELPER" -Si "$pkg" >/dev/null 2>&1 && res=0
  fi
  PKG_CACHE[$key]="$res"
  return "$res"
}

resolve_target() {
  # Imprime "tipo:paquete" o cadena vacía si la fuente no es instalable.
  local source="$1" arch_pkg="$2" aur_pkg="$3" flatpak_id="$4" pip_pkg="$5" cargo_pkg="$6"
  if [[ "$source" == "flatpak" && "$flatpak_id" != "-" ]]; then
    (( FLATPAK_AVAILABLE )) && printf 'flatpak:%s' "$flatpak_id"
    return
  fi
  if [[ "$arch_pkg" != "-" ]]; then
    local first="${arch_pkg%% *}"
    if pkg_available "$first"; then printf 'pacman:%s' "$arch_pkg"; fi
    return
  fi
  if [[ "$aur_pkg" != "-" ]] && (( WITH_AUR )); then
    local first="${aur_pkg%% *}"
    if aur_available "$first"; then printf 'aur:%s' "$aur_pkg"; else
      printf 'aur-pendiente:%s' "$aur_pkg"
    fi
    return
  fi
  if [[ "$pip_pkg" != "-" ]] && (( WITH_PIPX )); then printf 'pipx:%s' "$pip_pkg"; return; fi
  if [[ "$cargo_pkg" != "-" ]] && (( WITH_CARGO )); then printf 'cargo:%s' "$cargo_pkg"; return; fi
  return
}

make_plan() {
  local row source id arch_pkg aur_pkg flatpak_id pip_pkg cargo_pkg category est priority notes
  local target key status reason used=0
  local -a rows=()
  mapfile -t rows < <(awk -F'\t' 'NR>1 && NF>=11' "$CATALOG" | sort -t $'\t' -k10,10n -k9,9nr)

  declare -A counted=()
  declare -A skipped_pkg=()

  for row in "${rows[@]}"; do
    IFS=$'\t' read -r source id arch_pkg aur_pkg flatpak_id pip_pkg cargo_pkg category est priority notes <<<"$row"

    if (( priority > MAX_PRIORITY )); then continue; fi
    if [[ "$PROFILE" == "games" && "$category" != "games" && "$priority" -gt 1 ]]; then continue; fi

    target="$(resolve_target "$source" "$arch_pkg" "$aur_pkg" "$flatpak_id" "$pip_pkg" "$cargo_pkg")"
    if [[ -z "$target" ]]; then
      # Fuente no instalable en Arch: se documenta, no cuenta como fallo.
      PLAN_ROWS+=("omitido|$source|$id|-|$est|$category|sin equivalente en Arch o backend desactivado")
      continue
    fi

    # Deduplicar por destino real (p. ej. ffmpeg vía apt y vía snap).
    key="${target#*:}"
    if [[ -n "${counted[$key]+x}" ]]; then continue; fi

    status="instalar"; reason=""
    if [[ "$target" == aur-pendiente:* ]]; then
      target="${target/aur-pendiente:/aur:}"
      if [[ -z "$AUR_HELPER" ]]; then
        status="omitido"; reason="requiere ayudante AUR (yay/paru)"
      else
        status="omitido"; reason="paquete AUR no encontrado"
      fi
    fi

    if [[ "$status" == "instalar" ]]; then
      if (( used + est > BUDGET_MB )); then
        status="sin-espacio"; reason="no caben $est MB con $BUDGET_MB MB de presupuesto"
      else
        used=$(( used + est )); counted[$key]=1
      fi
    fi
    PLAN_ROWS+=("$status|$source|$id|$target|$est|$category|$reason")
  done

  PLANNED_MB="$used"
  PLANNED_GB="$(awk -v m="$used" 'BEGIN{printf "%.2f", m/1024}')"
}

print_plan() {
  local status source id target est category reason
  local n_install=0 n_skip=0 n_space=0
  printf '\n%s%s%s\n' "$c_bold" "== Plan de instalación (perfil: $PROFILE) ==" "$c_reset"
  printf '  %-14s %-10s %-34s %8s  %s\n' "ESTADO" "FUENTE" "DESTINO" "EST. MB" "NOTA"
  for row in "${PLAN_ROWS[@]}"; do
    IFS='|' read -r status source id target est category reason <<<"$row"
    case "$status" in
      instalar)   printf '  %s%-14s%s %-10s %-34s %8s  %s\n' "$c_green" "$status" "$c_reset" "$source" "$target" "$est" "$category"; n_install=$((n_install+1)) ;;
      sin-espacio) printf '  %s%-14s%s %-10s %-34s %8s  %s\n' "$c_yellow" "$status" "$c_reset" "$source" "$id" "$est" "$reason"; n_space=$((n_space+1)) ;;
      *)          (( VERBOSE )) && printf '  %s%-14s%s %-10s %-34s %8s  %s\n' "$c_blue" "$status" "$c_reset" "$source" "$id" "$est" "$reason"; n_skip=$((n_skip+1)) ;;
    esac
  done
  printf '\n  A instalar: %s  |  sin espacio: %s  |  omitidos: %s\n' "$n_install" "$n_space" "$n_skip"
  printf '  Tamaño estimado: %s MB (%s GB), presupuesto: %s MB, libre real: %s GB\n\n' \
    "$PLANNED_MB" "$PLANNED_GB" "$BUDGET_MB" "$DISK_FREE_GB"
  N_INSTALL=$n_install; N_SPACE=$n_space; N_SKIP=$n_skip
}

write_report() {
  [[ -z "$REPORT" ]] && return 0
  local status source id target est category reason first=1
  {
    printf '{\n'
    printf '  "generado": "%s",\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    printf '  "version": "%s",\n' "$VERSION"
    printf '  "perfil": "%s",\n' "$(json_escape "$PROFILE")"
    printf '  "sistema_detectado": "%s",\n' "$(json_escape "$OS_PRETTY")"
    printf '  "escritorio_detectado": "%s",\n' "$(json_escape "$DESKTOP_DETECTED")"
    printf '  "discos": {"dispositivo": "%s", "gb_totales": %s, "gb_libres": %s, "presupuesto_mb": %s},\n' \
      "$(json_escape "${ROOT_DEVICE:-desconocido}")" "$DISK_SIZE_GB" "$DISK_FREE_GB" "$BUDGET_MB"
    printf '  "resumen": {"instalar": %s, "sin_espacio": %s, "omitidos": %s, "mb_estimados": %s},\n' \
      "$N_INSTALL" "$N_SPACE" "$N_SKIP" "$PLANNED_MB"
    printf '  "elementos": [\n'
    for row in "${PLAN_ROWS[@]}"; do
      IFS='|' read -r status source id target est category reason <<<"$row"
      (( first )) || printf ',\n'; first=0
      printf '    {"estado":"%s","fuente":"%s","id":"%s","destino":"%s","mb":%s,"categoria":"%s","nota":"%s"}' \
        "$(json_escape "$status")" "$(json_escape "$source")" "$(json_escape "$id")" \
        "$(json_escape "$target")" "$est" "$(json_escape "$category")" "$(json_escape "$reason")"
    done
    printf '\n  ]\n}\n'
  } >"$REPORT"
  ok "Plan guardado en $REPORT"
}

# ---------------------------------------------------------------------------
# 4. Instalación
# ---------------------------------------------------------------------------
execute_install() {
  local status source id target est category reason
  local -a official=() aur=() flatpaks=() pips=() cargos=()
  declare -A seen_cmd=()
  for row in "${PLAN_ROWS[@]}"; do
    IFS='|' read -r status source id target est category reason <<<"$row"
    [[ "$status" == "instalar" ]] || continue
    local kind="${target%%:*}" pkg="${target#*:}"
    [[ -n "${seen_cmd[$target]+x}" ]] && continue
    seen_cmd[$target]=1
    case "$kind" in
      pacman)  official+=("$pkg") ;;
      aur)     aur+=("$pkg") ;;
      flatpak) flatpaks+=("$pkg") ;;
      pipx)    pips+=("$pkg") ;;
      cargo)   cargos+=("$pkg") ;;
    esac
  done

  local failures=0
  if (( ${#official[@]} )); then
    info "Instalando ${#official[@]} paquetes oficiales con pacman..."
    if (( DRY_RUN )); then printf '    pacman -S --noconfirm --needed %s\n' "${official[*]}"
    else run_priv pacman -S --noconfirm --needed "${official[@]}" || failures=$((failures+1)); fi
  fi
  if (( ${#aur[@]} )); then
    if [[ -n "$AUR_HELPER" ]]; then
      info "Instalando ${#aur[@]} paquetes AUR con $AUR_HELPER..."
      if (( DRY_RUN )); then printf '    %s -S --noconfirm --needed %s\n' "$AUR_HELPER" "${aur[*]}"
      else run_priv "$AUR_HELPER" -S --noconfirm --needed "${aur[@]}" || failures=$((failures+1)); fi
    else
      warn "Hay ${#aur[@]} paquetes AUR pero no hay ayudante; instala yay o paru y vuelve a ejecutar."
    fi
  fi
  if (( ${#flatpaks[@]} )); then
    info "Instalando ${#flatpaks[@]} Flatpaks desde Flathub..."
    if (( DRY_RUN )); then
      printf '    flatpak remote-add --if-not-exists flathub ...\n'
      printf '    flatpak install -y flathub %s\n' "${flatpaks[*]}"
    else
      run_priv flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || true
      local fp
      for fp in "${flatpaks[@]}"; do
        run_priv flatpak install -y flathub "$fp" || failures=$((failures+1))
      done
    fi
  fi
  if (( ${#pips[@]} )); then
    info "Instalando ${#pips[@]} herramientas Python con pipx..."
    local pp
    for pp in "${pips[@]}"; do
      if (( DRY_RUN )); then printf '    pipx install %s\n' "$pp"
      else run_priv pipx install "$pp" || failures=$((failures+1)); fi
    done
  fi
  if (( ${#cargos[@]} )); then
    info "Compilando ${#cargos[@]} herramientas Rust con cargo..."
    local cc
    for cc in "${cargos[@]}"; do
      if (( DRY_RUN )); then printf '    cargo install %s\n' "$cc"
      else run_priv cargo install "$cc" || failures=$((failures+1)); fi
    done
  fi

  printf '\n'
  if (( failures )); then
    warn "$failures grupo(s) terminaron con errores; revisa el log: $LOGFILE"
    return 1
  fi
  ok "Instalación completada. Log: $LOGFILE"
}

bootstrap_target() {
  (( BOOTSTRAP )) || return 0
  [[ -n "$ROOT" ]] || die "--bootstrap requiere --root DIR"
  (( ASSUME_YES )) || die "--bootstrap requiere --yes por seguridad"
  [[ ! -e "$ROOT/bin/bash" ]] || die "$ROOT ya contiene un sistema; no se sobrescribirá"
  mkdir -p "$ROOT"
  info "Ejecutando pacstrap en $ROOT (base linux linux-firmware git base-devel sudo)..."
  if (( DRY_RUN )); then
    printf '    pacstrap -K %s base linux linux-firmware git base-devel sudo\n' "$ROOT"
    return 0
  fi
  pacstrap -K "$ROOT" base linux linux-firmware git base-devel sudo
  info "Instalando yay desde AUR dentro del chroot..."
  arch-chroot "$ROOT" /bin/bash -lc '
    cd /tmp &&
    git clone --depth 1 https://aur.archlinux.org/yay.git &&
    cd yay &&
    makepkg --asroot --noconfirm -sri
  ' || warn "No se pudo instalar yay automáticamente; instálalo manualmente."
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  log "arch-autoinstall $VERSION — inicio"
  echo
  printf '%s%s%s\n' "$c_bold" "== Entorno ==" "$c_reset"
  detect_environment
  printf '  Sistema anfitrión: %s\n' "$OS_PRETTY"
  printf '  Escritorio detectado: %s (el script es independiente del escritorio)\n' "$DESKTOP_DETECTED"
  printf '  Destino: %s\n' "${ROOT:-sistema actual}"
  printf '  pacman: %s | AUR helper: %s | Flatpak: %s\n' \
    "$([[ $PACMAN_AVAILABLE == 1 ]] && echo sí || echo no)" \
    "${AUR_HELPER:-ninguno}" \
    "$([[ $FLATPAK_AVAILABLE == 1 ]] && echo sí || echo no)"
  if (( ! PACMAN_AVAILABLE )); then
    warn "Este equipo no es Arch/Manjaro: se generará un plan estimado, no se instalará nada."
  fi

  detect_disks
  bootstrap_target
  make_plan
  print_plan
  write_report
  log "Plan: $N_INSTALL a instalar, $N_SPACE sin espacio, $N_SKIP omitidos, ${PLANNED_MB} MB"

  if (( PLAN_ONLY )); then
    info "Modo --plan-only: no se instala nada."
    exit 0
  fi
  if (( N_INSTALL == 0 )); then
    warn "No hay elementos instalables con los filtros actuales. No se hace nada."
    exit 0
  fi
  if (( ! PACMAN_AVAILABLE )) && [[ -z "$ROOT" ]]; then
    warn "Sistema no Arch: imposible instalar. Usa una Live ISO de Arch/Manjaro o --root."
    exit 0
  fi

  if (( ! ASSUME_YES )); then
    printf '%s¿Continuar con la instalación? [s/N] %s' "$c_bold" "$c_reset"
    local answer; read -r answer || answer="n"
    case "$answer" in s|S|si|SI|sí|Sí) ;; *) info "Cancelado por el usuario."; exit 0 ;; esac
  fi
  execute_install
  log "arch-autoinstall $VERSION — fin"
}

main "$@"
