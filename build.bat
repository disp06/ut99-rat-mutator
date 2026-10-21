@echo off
rem Builds CustomRatPkg.u (the rat model) and RatMutatorV2.u with UCC,
rem and installs both into Unreal Tournament. Edit UTDIR if needed.
setlocal
set "UTDIR=D:\SteamLibrary\steamapps\common\Unreal Tournament"
set "SRC=%~dp0"

if not exist "%UTDIR%\System\UCC.exe" (
  echo UCC.exe not found in "%UTDIR%\System". Edit UTDIR in build.bat.
  pause
  exit /b 1
)

echo Copying sources into "%UTDIR%" ...
for %%P in (CustomRatPkg RatMutatorV2) do (
  if exist "%UTDIR%\%%P" rmdir /S /Q "%UTDIR%\%%P"
  xcopy /E /I /Q /Y "%SRC%%%P" "%UTDIR%\%%P" >nul
  if exist "%UTDIR%\System\%%P.u" del "%UTDIR%\System\%%P.u"
)
copy /Y "%SRC%RatMutatorV2.int" "%UTDIR%\System\RatMutatorV2.int" >nul
copy /Y "%SRC%RatMakeV2.ini" "%UTDIR%\System\RatMakeV2.ini" >nul

echo Compiling ...
pushd "%UTDIR%\System"
UCC.exe make ini=RatMakeV2.ini > "%SRC%build.log" 2>&1
set "RESULT=%ERRORLEVEL%"
popd
if exist "%UTDIR%\System\UCC.log" copy /Y "%UTDIR%\System\UCC.log" "%SRC%ucc.log" >nul

if exist "%UTDIR%\System\RatMutatorV2.u" (
  echo BUILD OK >> "%SRC%build.log"
  echo BUILD OK - CustomRatPkg.u and RatMutatorV2.u installed in "%UTDIR%\System"
) else (
  echo BUILD FAILED, exit code %RESULT% >> "%SRC%build.log"
  echo BUILD FAILED - see build.log / ucc.log
)
if not "%1"=="nopause" pause
