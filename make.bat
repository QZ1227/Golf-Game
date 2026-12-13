@echo off
setlocal

set "TARGET=%~1"
if not defined TARGET set "TARGET=golf"
if not defined LINKER set "LINKER=link.exe"

if not exist "%TARGET%.asm" (
    echo Source file not found: %TARGET%.asm
    goto failed
)

ML /c /coff /Zi "%TARGET%.asm"
if errorlevel 1 goto failed

"%LINKER%" /INCREMENTAL:no /debug /subsystem:console /entry:start /out:"%TARGET%.exe" "%TARGET%.obj" Kernel32.lib Irvine32.lib user32.lib
if errorlevel 1 goto failed

echo Built %TARGET%.exe
dir "%TARGET%.asm" "%TARGET%.obj" "%TARGET%.exe"
endlocal
exit /b 0

:failed
echo Build failed for %TARGET%.
pause
endlocal
exit /b 1
