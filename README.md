# Mirror Status
- GitHub: https://github.com/BENDER35/sc_autoinst_arch_C20
- GitLab: https://gitlab.com/BENDER_5000/sc_autoinst_arch_C20

This project is mirrored between GitHub and GitLab for backup and accessibility.


Instalación automática, en **Arch Linux** y **Manjaro**, del software que estaba instalado en este equipo (Ubuntu 26.04 con XFCE). El script es **independiente del entorno de escritorio**: funciona igual con GNOME, KDE Plasma, XFCE, LXQt, i3, sway, Hyprland o sin escritorio.

> **Seguridad:** el script **no formatea, no borra particiones y no instala un sistema base** salvo que se pida explícitamente con `--bootstrap`. Detecta discos, calcula un plan y solo instala paquetes tras confirmación.

## Qué hace

1. **Inventario**: 521 paquetes APT manuales, 54 Flatpaks, 25 snaps, 14 fórmulas Homebrew, 13 herramientas pipx y 6 binarios Cargo, volcados en [`inventory/`](inventory/).
2. **Traducción**: [`catalog/apps.tsv`](catalog/apps.tsv) mapea cada aplicación a su paquete oficial de Arch, paquete AUR, ID de Flathub, paquete pipx o crate de Cargo. Los componentes exclusivos de Debian/Ubuntu (kernel, `apt`, `lib*`, `*-dev`, snaps base) se omiten a propósito.
3. **Detección de disco**: enumera discos y particiones con `lsblk`, identifica la partición raíz con `findmnt` y calcula tamaño total, usado y libre con `df -B1`.
4. **Verificación de viabilidad**: comprueba qué paquetes existen en los repositorios (`pacman -Si`), cuáles requieren AUR y cuáles necesitan Flatpak; descarta duplicados y aplica un presupuesto de espacio (`--min-free-gb`, 5 GB por defecto).
5. **Instalación**: `pacman -S --noconfirm --needed`, ayudante AUR (yay/paru/trizen/pikaur), `flatpak install flathub`, `pipx` y `cargo install` (estos dos últimos opcionales).

## Inicio rápido

```bash
git clone https://github.com/BENDER35/sc_autoinst_arch_C20.git
cd sc_autoinst_arch_C20

# 1) Solo ver el plan (no instala nada, funciona incluso desde Ubuntu)
./arch-autoinstall.sh --plan-only --report plan.json

# 2) Simular la instalación
./arch-autoinstall.sh --dry-run

# 3) Instalar en el sistema actual (Arch/Manjaro)
sudo ./arch-autoinstall.sh --yes

# 4) Instalar en un Arch ya montado en /mnt
sudo ./arch-autoinstall.sh --root /mnt --yes

# 5) Arrancar desde cero: base + aplicaciones en /mnt
sudo ./arch-autoinstall.sh --root /mnt --bootstrap --yes
```

Opciones principales: `--profile core|user|full|games`, `--min-free-gb N`, `--no-aur`, `--no-flatpak`, `--with-pipx`, `--with-cargo`, `--verbose`. Ver `./arch-autoinstall.sh --help`.

## Estructura

| Ruta | Contenido |
|---|---|
| `arch-autoinstall.sh` | Script principal (Bash, sin dependencias externas además de pacman/lsblk/findmnt/df) |
| `catalog/apps.tsv` | Catálogo de equivalencias (346 entradas) |
| `inventory/*.txt` | Inventario original extraído de este equipo |
| `inventory/summary.json` | Resumen del inventario y del disco detectado |
| `inventory/generate-inventory.sh` | Regenera el inventario en otro equipo Debian/Ubuntu |
| `docs/GUIA_ES.md` | Guía didáctica en español |
| `docs/GUIDE_EN.md` | Guía didáctica en inglés |
| `docs/GUÍA_AST.md` | Guía didáctica en asturiano (bable) |
| `scripts/mirror.sh` | Sincronización bidireccional GitHub ↔ GitLab |
| `.github/workflows/mirror.yml` | GitHub Actions → GitLab |
| `.gitlab-ci.yml` | GitLab CI → GitHub |

## Réplica automática bidireccional

- **GitHub**: https://github.com/BENDER35/sc_autoinst_arch_C20
- **GitLab**: https://gitlab.com/BENDER_5000/sc_autoinst_arch_C20

Cada repositorio contiene una **deploy key de solo escritura** del otro. Los workflows clonan el origen, comparan el árbol de archivos y, solo si hay cambios, crean un commit `chore(mirror): ...` y hacen push. Si el contenido ya es idéntico, no hacen nada: así se evita el bucle infinito de espejos.

Para más detalle, consulta la sección «Mirror» de las guías.

## Licencia

MIT — ver [`LICENSE`](LICENSE).

## Uso en Windows

- **WSL2 (recomendado):** `wsl --install`, después abre Ubuntu y ejecuta los scripts `.sh` como en Linux.
- **PowerShell nativo:** los scripts de espejo tienen versión `.ps1` en `scripts/`:

```powershell
$env:GITLAB_TOKEN = "tu-token-de-gitlab"
.\scripts\mirror-to-gitlab.ps1
$env:GH_TOKEN = "tu-token-de-github"
.\scripts\mirror-to-github.ps1
```

- Si el script principal solo existe en Bash, ejecútalo desde WSL o Git Bash.


## Uso en Android

- **Termux (recomendado):** instala Termux desde F-Droid y ejecuta `pkg update && pkg install git openssh`; después clona el repositorio con `git clone <url>`.
- **Scripts de espejo para Termux:** están en `scripts/` con el sufijo `.termux.sh`:

```bash
export GITLAB_TOKEN="tu-token-de-gitlab"
./scripts/mirror-to-gitlab.termux.sh
export GH_TOKEN="tu-token-de-github"
./scripts/mirror-to-github.termux.sh
```

- Los scripts `.sh` originales también funcionan en Termux. Si alguna herramienta requiere escritorio, usa `proot-distro install ubuntu`.


## Versión Windows (.NET)

El espejo también está implementado en C#/.NET 10 en `dotnet/MirrorNet`:

```powershell
cd dotnet\MirrorNet
dotnet publish -c Release -r win-x64 --self-contained false
$env:GITLAB_TOKEN = "tu-token-de-gitlab"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=gitlab
$env:GH_TOKEN = "tu-token-de-github"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=github
```

Los repositorios de destino ya vienen configurados en `mirror.json`; también puedes indicarlos con `--repo=owner/name.git`.

<!-- PLATAFORMAS:INICIO -->
## Plataformas: Windows · Android (APK) · Termux y espejo GitHub <-> GitLab

| Plataforma | Versión en este repo | Uso |
|---|---|---|
| Linux | Programa principal del repo (`arch-autoinstall.sh`) | Ejecuta el programa como indica el README principal |
| Windows | `windows/sc-autoinst-arch-c20.cmd` / `windows/sc-autoinst-arch-c20.ps1` | `powershell -ExecutionPolicy Bypass -File windows\sc-autoinst-arch-c20.ps1 --list` · `windows\sc-autoinst-arch-c20.cmd` |
| Android (APK) | `android/sc-autoinst-arch-c20.apk` (WebView + puente a Termux) | Instala el APK y pulsa «Ejecutar en Termux» (requiere Termux de F-Droid) |
| Termux | `termux/sc-autoinst-arch-c20.sh` | `bash termux/sc-autoinst-arch-c20.sh --install` · `bash termux/sc-autoinst-arch-c20.sh --list` · `bash termux/sc-autoinst-arch-c20.sh --run 1` |

- **Espejo bidireccional automático:** GitHub: https://github.com/BENDER35/sc_autoinst_arch_C20 · GitLab: https://gitlab.com/BENDER_5000/sc_autoinst_arch_C20
- GitLab → GitHub: *push mirror* nativo de GitLab (Settings → Repository → Mirroring) + respaldo `mirror-pull-gitlab.yml`.
- GitHub → GitLab: workflow `mirror-to-gitlab.yml` + `scripts/mirror.sh --to gitlab` (sin `--force`; si diverge, avisa).
- Verificar sin escribir: `bash scripts/mirror.sh --to gitlab --verify` y `bash scripts/mirror.sh --to github --verify`.
- Detalle completo y comandos de compilación: [`PLATAFORMAS.md`](PLATAFORMAS.md).
<!-- PLATAFORMAS:FIN -->
