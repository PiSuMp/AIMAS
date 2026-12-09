@echo off
REM Lists all transect videos (name, fps, duration) WITHOUT running the detector. Check the names before 03_run.bat.
REM Usage: 02_check.bat <folder with the transect videos> <output folder>
if "%~2"=="" (echo Usage: 02_check.bat ^<video folder^> ^<output folder^> & exit /b 1)
call "%~dp0_activate.bat"
python run_transects.py --videos "%~1" --out "%~2" --check > "%~dp0check_report.txt" 2>&1
type "%~dp0check_report.txt"
echo.
echo (also saved as check_report.txt)
