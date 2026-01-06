@echo off
setlocal
set RPA_HOME=C:\rpa
set RPA_EXE=%RPA_HOME%\RPAClient.exe
if exist "%RPA_EXE%" (
  start "" "%RPA_EXE%"
) else (
  echo RPA executable not found at "%RPA_EXE%"
)
endlocal
