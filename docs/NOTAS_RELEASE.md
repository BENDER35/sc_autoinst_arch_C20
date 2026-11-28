# Release v1.0.0 — sc_autoinst_arch_C20

Primera versión pública.

## Incluye

- `arch-autoinstall.sh`: instalador para Arch Linux y Manjaro, independiente del escritorio.
- Detección de particiones y tamaño de disco (`lsblk`, `findmnt`, `df -B1`).
- Comprobación de viabilidad: repositorios oficiales, AUR, Flathub y presupuesto de espacio.
- Catálogo con 346 equivalencias desde Ubuntu 26.04 (APT, Snap, Flatpak, Brew, pipx, Cargo).
- Guías didácticas en español, inglés y asturiano (bable).
- Mirror automático bidireccional GitHub ↔ GitLab mediante deploy keys.
- ZIP de distribución con todos los archivos.

## Uso rápido

```bash
unzip sc_autoinst_arch_C20.zip
cd sc_autoinst_arch_C20
./arch-autoinstall.sh --plan-only --report plan.json
sudo ./arch-autoinstall.sh --yes
```

## Cambios

- `feat`: instalador inicial, catálogo, inventario y guías trilingües.
- `feat`: mirror bidireccional con protección anti-bucle `[skip mirror]`.
- `docs`: registro de verificación del mirror.
