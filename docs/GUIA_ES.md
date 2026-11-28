# Guía didáctica — instalación automática en Arch/Manjaro

Esta guía explica, paso a paso, cómo usar `arch-autoinstall.sh` para llevar el software de un equipo Debian/Ubuntu a un sistema Arch Linux o Manjaro. No hace falta saber qué escritorio usa el destino: el script detecta el entorno pero **no depende de él**.

---

## 1. Preparación

Necesitas:

- Una Live ISO de **Arch Linux** o **Manjaro** (o un sistema Arch ya instalado).
- Conexión a Internet.
- Al menos **5 GB libres** más el espacio de las aplicaciones (configurable con `--min-free-gb`).
- Si vas a instalar paquetes AUR, un ayudante (`yay`, `paru`, `trizen` o `pikaur`).

Descarga el proyecto:

```bash
git clone https://github.com/BENDER35/sc_autoinst_arch_C20.git
cd sc_autoinst_arch_C20
```

> En una Live ISO de Arch es posible que `git` no esté instalado. Instálalo primero con
> `pacman -Sy git` (en Manjaro ya suele estar).

---

## 2. Conocer el disco antes de instalar

El script muestra automáticamente las particiones. Puedes hacerlo a mano:

```bash
lsblk -f              # discos, particiones, tipo de sistema de archivos y montaje
findmnt -T /          # dispositivo donde está montada la raíz
df -h /               # tamaño, usado y libre en GB
```

Salida real de este equipo:

```text
sdb       931,5G disk
├─sdb1      1G part vfat   /boot/efi
└─sdb2    930,5G part ext4  /
Destino: / (/dev/sdb2)
Partición/montaje: 914.8 GB | usados: 580.4 GB | libres: 287.9 GB (67%)
```

**Cómo interpretarlo:** `sdb2` es la partición raíz, mide unos 931 GB y tiene 288 GB libres. El script reserva 5 GB y con los 283 GB restantes calcula cuántas aplicaciones caben. Si no caben, marca el elemento como `sin-espacio` en lugar de instalarlo a ciegas.

---

## 3. Generar el plan (sin tocar nada)

```bash
./arch-autoinstall.sh --plan-only --report plan.json
```

Verás una tabla con estados:

| Estado | Significado |
|---|---|
| `instalar` | Se instalará: existe en repositorios/AUR/Flathub y cabe en el disco. |
| `sin-espacio` | Existe, pero no cabe con el margen reservado. |
| `omitido` | No tiene equivalente en Arch (por ejemplo `apt`, bases de snaps o paquetes `-dev` de Debian). |

El archivo `plan.json` contiene la misma información en formato máquina, con el dispositivo, los GB detectados y una lista de elementos.

Perfiles disponibles:

```bash
--profile core    # solo lo imprescindible (base-devel, git, curl, ffmpeg, etc.)
--profile user    # por defecto: imprescindible + aplicaciones de uso habitual
--profile full    # todo el catálogo, incluidos juegos pesados
--profile games   # aplicaciones de juegos + lo imprescindible
```

Ejemplo restrictivo:

```bash
./arch-autoinstall.sh --plan-only --profile core --min-free-gb 20
```

---

## 4. Probar antes de instalar

```bash
./arch-autoinstall.sh --dry-run
```

Muestra las órdenes exactas que se ejecutarían, por ejemplo:

```text
pacman -S --noconfirm --needed base-devel curl git ...
yay -S --noconfirm --needed brave-browser discord ...
flatpak install -y flathub org.kde.kdenlive
```

---

## 5. Instalar

### 5.1 En el sistema actual

Arranca la Live ISO, monta tu sistema (o usa el instalado) y ejecuta:

```bash
sudo ./arch-autoinstall.sh            # pregunta confirmación
sudo ./arch-autoinstall.sh --yes      # sin preguntar
```

### 5.2 En un sistema montado en `/mnt`

```bash
sudo mount /dev/sdb2 /mnt
sudo mount /dev/sdb1 /mnt/boot/efi    # si corresponde
sudo ./arch-autoinstall.sh --root /mnt --yes
```

Con `--root`, todas las órdenes se ejecutan dentro de `arch-chroot /mnt`. Es la forma recomendada cuando instalas desde una Live ISO.

### 5.3 Partir de cero (bootstrap)

```bash
sudo ./arch-autoinstall.sh --root /mnt --bootstrap --yes
```

Esto ejecuta `pacstrap -K /mnt base linux linux-firmware git base-devel sudo`, instala `yay` desde AUR dentro del chroot y después aplica el plan de aplicaciones. **Solo funciona si `/mnt` está vacío**: nunca sobrescribe un sistema existente.

Después del bootstrap todavía debes configurar `fstab`, zona horaria, idioma, usuario y cargador de arranque, igual que en una instalación manual de Arch.

---

## 6. Opciones avanzadas

| Opción | Para qué sirve |
|---|---|
| `--no-aur` | Instalar solo paquetes oficiales; útil en Manjaro estable o entornos sin AUR. |
| `--no-flatpak` | No instalar las 54 apps de Flathub. |
| `--with-pipx` | Añade las 13 herramientas Python (`yt-dlp`, `gallery-dl`, `spotdl`…). |
| `--with-cargo` | Compila las 6 herramientas Rust (`cargo-cache`, `wisodown`…). Puede tardar bastante. |
| `--verbose` | Muestra también los elementos omitidos y su motivo. |
| `--report plan.json` | Guarda el informe JSON. |
| `--logfile ruta` | Cambia el log (variable de entorno `LOGFILE`). |

Ejemplo completo:

```bash
sudo ./arch-autoinstall.sh --root /mnt --profile full \
  --min-free-gb 10 --with-pipx --no-flatpak --report /tmp/plan.json --yes
```

---

## 7. Mi espejo (mirror) GitHub ↔ GitLab

Los dos repositorios se sincronizan automáticamente en ambos sentidos:

- GitHub → GitLab: `.github/workflows/mirror.yml` (GitHub Actions).
- GitLab → GitHub: `.gitlab-ci.yml` (GitLab CI).

Cada lado guarda como secreto la **clave SSH privada de una deploy key** creada en el otro repositorio. `scripts/mirror.sh` hace lo siguiente:

1. Clona el origen y el destino.
2. Compara los árboles de archivos (`diff -qr --exclude=.git`).
3. Si son iguales, termina sin hacer nada (esto corta el bucle de espejo).
4. Si hay diferencias, copia el contenido, crea un commit `chore(mirror): ...` y hace push.

### Verificar que funciona

1. Haz un commit en GitHub y espera ~1 minuto.
2. Comprueba en GitLab que aparece el mismo commit: `git log --oneline -3`.
3. Haz un commit directo en GitLab y comprueba que llega a GitHub.
4. Mira el estado de la pipeline en GitLab y del workflow en GitHub (ambos deben estar en verde).

### Reponer una clave

Si caduca o se borra el secreto, genera un par nuevo:

```bash
ssh-keygen -t ed25519 -N '' -f /tmp/nueva_key
```

Añade la pública como deploy key (con permiso de escritura) en el repositorio de destino y guarda la privada en el secreto `GL_DEPLOY_KEY` (GitHub) o en la variable enmascarada `GH_DEPLOY_KEY_B64` (GitLab).

---

## 8. Problemas frecuentes

| Síntoma | Solución |
|---|---|
| `No se encontró el catálogo` | Ejecuta el script desde la raíz del repositorio o usa `--catalog`. |
| `no parece un sistema Arch` | El `--root` debe contener `/bin/bash` y `/usr/bin/pacman`, o usa `--bootstrap`. |
| `requiere ayudante AUR` | Instala `yay`: `pacman -S --needed git base-devel && git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si`. |
| `sin-espacio` en casi todo | Baja `--min-free-gb` o libera espacio; revisa `df -h`. |
| Flatpak falla al añadir Flathub | Comprueba la fecha del sistema: `timedatectl set-ntp true`. |
| El mirror no dispara | Revisa que la rama sea `main`, que el secreto exista y que la pipeline esté habilitada. |

---

## 9. Descargar la release

La release contiene un ZIP con el código, el catálogo y las guías:

```bash
curl -L -o sc_autoinst_arch_C20.zip \
  https://github.com/BENDER35/sc_autoinst_arch_C20/releases/latest/download/sc_autoinst_arch_C20.zip
unzip sc_autoinst_arch_C20.zip
```

También está disponible como release en GitLab.
