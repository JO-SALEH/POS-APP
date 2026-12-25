@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
echo ================================================
echo  JO POS - build APK
echo ================================================

where flutter >nul 2>nul
if errorlevel 1 (
  echo [X] Flutter is not installed or not in PATH.
  echo     Install: https://docs.flutter.dev/get-started/install/windows/mobile
  pause & exit /b 1
)

if not exist android (
  echo [1/5] Creating the Android project...
  copy /y pubspec.yaml pubspec.yaml.bak >nul
  call flutter create --platforms=android --project-name jo_pos_mobile --org com.joroyalty .
  if errorlevel 1 goto :err
  copy /y pubspec.yaml.bak pubspec.yaml >nul
  del pubspec.yaml.bak
  if exist test rmdir /s /q test
) else (
  echo [1/5] android\ already exists - skipping flutter create
)

echo [2/5] Patching permissions / name / icons...
python tools\patch_android.py 2>nul || py tools\patch_android.py
if errorlevel 1 goto :err

echo [3/5] Getting packages...
call flutter pub get
if errorlevel 1 goto :err

echo [4/5] Checking the code (flutter analyze + tests)...
call flutter analyze --no-fatal-infos --no-fatal-warnings
call flutter test test_importer
if errorlevel 1 (
  echo.
  echo [!] Some tests failed - see above. The APK is still built so you can try it.
)

echo [5/5] Building release APK...
call flutter build apk --release
if errorlevel 1 goto :err

if not exist dist mkdir dist
copy /y build\app\outputs\flutter-apk\app-release.apk dist\JO_POS.apk >nul
echo.
echo  DONE:  %~dp0dist\JO_POS.apk
echo  Copy it to the phone and install (allow "unknown sources").
pause
exit /b 0

:err
echo.
echo [X] Build failed - see the messages above.
pause
exit /b 1
