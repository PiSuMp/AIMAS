@echo off
REM Runs RT-DETRv4 on all transect videos (1 frame per second). Can be stopped and restarted: finished videos are skipped.
REM Usage: 03_run.bat <folder with the transect videos> <output folder>
if "%~2"=="" (echo Usage: 03_run.bat ^<video folder^> ^<output folder^> & exit /b 1)
call "%~dp0_activate.bat"
python run_transects.py --videos "%~1" --out "%~2" 2>&1
