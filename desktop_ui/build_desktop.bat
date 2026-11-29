@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
echo ================================================
echo  JO PHARMA Desktop (Flutter) - build for Windows
echo ================================================

where flutter >nul 2>nul
if errorlevel 1 (
  echo [X] Flutter is not installed or not in PATH.
  pause & exit /b 1
)

if not exist windows (
  echo [1/4] Creating the Windows project...
  copy /y pubspec.yaml pubspec.yaml.bak >nul
  call flutter create --platforms=windows --project-name jo_pharma_desktop --org com.joroyalty .
  if errorlevel 1 goto :err
  copy /y pubspec.yaml.bak pubspec.yaml >nul
  del pubspec.yaml.bak
  if exist test rmdir /s /q test
) else (
  echo [1/4] windows\ already exists - skipping flutter create
)

echo [2/4] Getting packages...
call flutter pub get
if errorlevel 1 goto :err

echo [3/4] Checking the code...
call flutter analyze --no-fatal-infos --no-fatal-warnings

echo [4/4] Building release...
call flutter build windows --release
if errorlevel 1 goto :err

echo.
echo  DONE:  %~dp0build\windows\x64\runner\Release\jo_pharma_desktop.exe
echo  1) start the engine:  python jo_engine.py   (in the JO PHARMA folder)
echo  2) run jo_pharma_desktop.exe
pause
exit /b 0

:err
echo.
echo [X] Build failed - see the messages above.
pause
exit /b 1
