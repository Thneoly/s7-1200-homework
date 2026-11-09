@echo off
REM All-in-one pipeline. LOGDIR = this script's dir via %~dp0 (runtime-resolved,
REM no hardcoded Chinese path, file stays pure ASCII).
set LOGDIR=%~dp0
echo ==== %date% %time% : step_all ==== > "%LOGDIR%run_all_log.txt"
powershell.exe -ExecutionPolicy Bypass -File "%LOGDIR%step_all.ps1" >> "%LOGDIR%run_all_log.txt" 2>&1
echo [trace] step_all rc=%errorlevel% >> "%LOGDIR%run_all_log.txt"
