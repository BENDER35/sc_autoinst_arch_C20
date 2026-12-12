@echo off
rem Lanzador Windows para 1 Solo ver el plan no instala nada, funciona incluso desde Ubuntu (delega en el .ps1 de esta carpeta)
setlocal
powershell -ExecutionPolicy Bypass -File "%~dp0sc-autoinst-arch-c20.ps1" %*
exit /b %ERRORLEVEL%
