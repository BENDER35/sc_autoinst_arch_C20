# Guía didáctica — instalación automática n'Arch/Manjaro

Esta guía esplica, pasu a pasu, cómo usar `arch-autoinstall.sh` pa llevar el software d'un equipu Debian/Ubuntu a un sistema Arch Linux o Manjaro. Nun importa l'escritoriu que use l'equipu: el script lu detecta pero **nun depende d'él** (GNOME, KDE Plasma, XFCE, LXQt, i3, sway, Hyprland o ensin escritoriu).

---

## 1. Preparación

Precises:

- Una imaxe ISO d'**Arch Linux** o **Manjaro** (o un sistema Arch yá instaláu).
- Conexón a Internet.
- Siquiera **5 GB llibres** más l'espaciu de les aplicaciones (camúdalo con `--min-free-gb`).
- Un ayudante d'AUR (`yay`, `paru`, `trizen` o `pikaur`) si quies instalar paquetes d'AUR.

Descarga'l proyeutu:

```bash
git clone https://github.com/BENDER35/sc_autoinst_arch_C20.git
cd sc_autoinst_arch_C20
```

> Nuna imaxe ISO d'Arch ye posible que `git` nun tea instaláu. Instálalu primero con
> `pacman -Sy git` (en Manjaro yá suel tar).

---

## 2. Conocer el discu enantes d'instalar

El script amuesa les particiones automáticamente. Tamién puedes facelo a mano:

```bash
lsblk -f              # discos, particiones, sistema de ficheros y montaxe
findmnt -T /          # dispositivu onde ta montada la raíz
df -h /               # tamañu, usáu y llibre en GB
```

Salida real d'esti equipu:

```text
sdb       931,5G disk
├─sdb1      1G part vfat   /boot/efi
└─sdb2    930,5G part ext4  /
Destín: / (/dev/sdb2)
Partición: 914.8 GB  |  usaos: 580.4 GB  |  llibres: 287.9 GB  (67%)
```

**Cómo interpretala:** `sdb2` ye la partición raíz, mide unos 931 GB y tien 288 GB llibres. El script reserva 5 GB y, col restu, calcula cuántes aplicaciones caben. Lo que nun cabe márcalo como `sin-espacio` en vez d'instalarlo a ciegues.

---

## 3. Xenerar el plan (ensin tocar nada)

```bash
./arch-autoinstall.sh --plan-only --report plan.json
```

Verás una tabla con estados:

| Estáu |Qué significa |
|---|---|
| `instalar` | Va instalase: esiste nos repositorios/AUR/Flathub y cabe nel discu. |
| `sin-espacio` | Esiste, pero nun cabe col marxe reserváu. |
| `omitido` | Nun tien equivalente n'Arch (por exemplu `apt`, bases de snaps o paquetes `-dev` de Debian). |

El ficheru `plan.json` tien los mesmos datos en formatu máquina, incluyíu'l dispositivu, los GB detectaos y tolos elementos.

Perfiles:

```bash
--profile core    # lo imprescindible namás (base-devel, git, curl, ffmpeg...)
--profile user    # por defectu: imprescindible + aplicaciones d'usu habitual
--profile full    # tol catálogu, incluyíos los xuegos pesaos
--profile games   # xuegos más lo imprescindible
```

Exemplu restrictivu:

```bash
./arch-autoinstall.sh --plan-only --profile core --min-free-gb 20
```

---

## 4. Probar enantes d'instalar

```bash
./arch-autoinstall.sh --dry-run
```

Amuesa les órdenes exactes que se executaríen, por exemplu:

```text
pacman -S --noconfirm --needed base-devel curl git ...
yay -S --noconfirm --needed brave-browser discord ...
flatpak install -y flathub org.kde.kdenlive
```

---

## 5. Instalar

### 5.1 Nel sistema actual

Arranca la imaxe ISO, monta'l sistema (o usa'l yá instaláu) y executa:

```bash
sudo ./arch-autoinstall.sh            # pregunta confirmación
sudo ./arch-autoinstall.sh --yes      # ensin preguntar
```

### 5.2 N'un sistema montáu en `/mnt`

```bash
sudo mount /dev/sdb2 /mnt
sudo mount /dev/sdb1 /mnt/boot/efi    # si toca
sudo ./arch-autoinstall.sh --root /mnt --yes
```

Con `--root`, toles órdenes execútense dientro de `arch-chroot /mnt`. Ye la forma encamentada cuando arranques dende una imaxe ISO.

### 5.3 Dende cero (bootstrap)

```bash
sudo ./arch-autoinstall.sh --root /mnt --bootstrap --yes
```

Esto executa `pacstrap -K /mnt base linux linux-firmware git base-devel sudo`, instala `yay` dende AUR dientro del chroot y dempués aplica'l plan d'aplicaciones. **Namás funciona si `/mnt` ta vacíu** y nunca sobrescribe un sistema esistente.

Dempués del bootstrap inda debes configurar `fstab`, la zona horaria, l'idioma, l'usuariu y el cargador d'arranque, igual que nuna instalación manual d'Arch.

---

## 6. Opciones avanzaes

| Opción | Pa qué sirve |
|---|---|
| `--no-aur` | Instalar namás paquetes oficiales; útil en Manjaro estable o n'ambientes con AUR cortáu. |
| `--no-flatpak` | Nun instalar les 54 aplicaciones de Flathub. |
| `--with-pipx` | Añadir les 13 ferramientes Python (`yt-dlp`, `gallery-dl`, `spotdl`...). |
| `--with-cargo` | Compilar les 6 ferramientes Rust (`cargo-cache`, `wisodown`...). Puede tardar abondo. |
| `--verbose` | Amosar tamién los elementos omitíos y el motivu. |
| `--report plan.json` | Guardar l'informe JSON. |
| `LOGFILE=ruta` | Camudar la ruta del log. |

Exemplu completu:

```bash
sudo ./arch-autoinstall.sh --root /mnt --profile full \
  --min-free-gb 10 --with-pipx --no-flatpak --report /tmp/plan.json --yes
```

---

## 7. El mio espeyu (mirror) GitHub ↔ GitLab

Los dos repositorios sincronícense automáticamente en dambos sentíos:

- GitHub → GitLab: `.github/workflows/mirror.yml` (GitHub Actions).
- GitLab → GitHub: `.gitlab-ci.yml` (GitLab CI).

Cada llau guarda como secretu la **clave SSH privada d'una deploy key** creada nel otru repositoriu. `scripts/mirror.sh` fai lo siguiente:

1. Clona l'orixe y el destín.
2. Compara los árboles de ficheros (`diff -qr --exclude=.git`).
3. Si son iguales, acaba ensin cambiar nada (así córtase'l bucle del espeyu).
4. Si hai diferencies, copia'l conteníu, crea un commit `chore(mirror): ...` y fai push.

### Verificar que funciona

1. Fai un commit en GitHub y espera ~1 minutu.
2. En GitLab comprueba que apaez el mesmu commit: `git log --oneline -3`.
3. Fai un commit direutu en GitLab y comprueba que llega a GitHub.
4. La pipeline de GitLab y el workflow de GitHub tienen de tar en verde.

### Reponer una clave

Si caduca o se borra'l secretu, xenera un par nuevu:

```bash
ssh-keygen -t ed25519 -N '' -f /tmp/clave_nueva
```

Añade la pública como deploy key (con permisu d'escritura) nel repositoriu de destín y guarda la privada nel secretu `GL_DEPLOY_KEY` (GitHub) o na variable enmascarada `GH_DEPLOY_KEY_B64` (GitLab).

---

## 8. Problemes frecuentes

| Síntoma | Solución |
|---|---|
| `No se encontró el catálogo` | Executa'l script dende la raíz del repositoriu o usa `--catalog`. |
| `no parece un sistema Arch` | `--root` precisa `/bin/bash` y `/usr/bin/pacman`, o usa `--bootstrap`. |
| `requiere ayudante AUR` | Instala `yay`: `pacman -S --needed git base-devel && git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si`. |
| Casi too sale `sin-espacio` | Baxa `--min-free-gb` o llibera discu; mira `df -h`. |
| Flatpak nun pue añadir Flathub | Comprueba'l reló: `timedatectl set-ntp true`. |
| El mirror nun dispara | Revisa la rama `main`, el secretu y que la pipeline tea activada. |

---

## 9. Descargar la release

La release contién un ZIP col códigu, el catálogu y les guíes:

```bash
curl -L -o sc_autoinst_arch_C20.zip \
  https://github.com/BENDER35/sc_autoinst_arch_C20/releases/latest/download/sc_autoinst_arch_C20.zip
unzip sc_autoinst_arch_C20.zip
```

Tamién ta publicada como release en GitLab.
