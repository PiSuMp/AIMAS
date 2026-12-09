@echo off
REM activates the environment created by 01_setup.bat
cd /d "%~dp0"
if exist ".venv\Scripts\activate.bat" (call .venv\Scripts\activate.bat) else (call conda activate aimas_rtdetr)
