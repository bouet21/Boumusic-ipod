@echo off
title Boumusic iPod Funnel Server
echo ====================================================
echo   Boumusic iPod Funnel Server (Windows)
echo ====================================================
set /p MUSIC_DIR="Carpeta de musica (Enter = %USERPROFILE%\Music): "
if "%MUSIC_DIR%"=="" set MUSIC_DIR=%USERPROFILE%\Music
set /p TOKEN="Token secreto (recomendado para Tailscale Funnel): "
echo.
echo Iniciando servidor en puerto 8765...
echo En otra ventana ejecuta:  tailscale funnel 8765
echo.
python "%~dp0boumusic_server.py" --dir "%MUSIC_DIR%" --port 8765 --token "%TOKEN%"
pause
