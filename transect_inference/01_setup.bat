@echo off
REM AIMAS RT-DETRv4 transect package - one-time setup. Run in "Anaconda Prompt" (or any cmd with Python 3.10-3.12).
cd /d "%~dp0"
where conda >nul 2>nul
if %errorlevel%==0 (
    echo Creating conda environment "aimas_rtdetr" ...
    call conda create -y -n aimas_rtdetr python=3.11 || goto :err
    call conda activate aimas_rtdetr || goto :err
) else (
    echo conda not found - creating a Python venv in .venv ...
    python -m venv .venv || goto :err
    call .venv\Scripts\activate.bat || goto :err
)
python -m pip install --upgrade pip
where nvidia-smi >nul 2>nul
if %errorlevel%==0 (
    echo NVIDIA GPU found - installing PyTorch with CUDA 12.8
    nvidia-smi -L
    python -m pip install torch torchvision --index-url https://download.pytorch.org/whl/cu128 || goto :err
) else (
    echo No NVIDIA GPU found - installing CPU PyTorch. Detection will be SLOW (roughly 1-3 s per frame^).
    python -m pip install torch torchvision || goto :err
)
python -m pip install -r requirements.txt || goto :err
python -c "import torch; print('torch', torch.__version__, '| CUDA available:', torch.cuda.is_available())"
echo.
echo Running the self-test ...
python selftest.py || goto :err
echo.
echo Setup finished. Next: 02_check.bat
pause
exit /b 0
:err
echo.
echo SETUP FAILED - see the messages above.
pause
exit /b 1
