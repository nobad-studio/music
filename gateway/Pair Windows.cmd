@echo off
cd /d "%~dp0"
echo Paste this token into NOBAD Music under API setup - Personal gateway token.
echo Running this file again replaces this device's previous token.
python server.py pair windows
pause
