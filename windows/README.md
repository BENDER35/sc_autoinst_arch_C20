# Windows — 1 Solo ver el plan no instala nada, funciona incluso desde Ubuntu

Versión Windows de este repo.

- Sin binario Windows previo detectado: usa el lanzador genérico.

Uso:

```powershell
 powershell -ExecutionPolicy Bypass -File windows\sc-autoinst-arch-c20.ps1 --list
 windows\sc-autoinst-arch-c20.cmd
```

El lanzador detecta .exe publicado, proyecto .NET, lanzador PowerShell/CMD de la raíz, Python, Java o shell vía WSL (ver PLATAFORMAS.md).
