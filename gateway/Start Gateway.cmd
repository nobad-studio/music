@echo off
cd /d "%~dp0"
if not defined AURA_MEDIA set "AURA_MEDIA=%USERPROFILE%\Music"
echo AURA will look for tracks in "%AURA_MEDIA%"
python server.py
pause
