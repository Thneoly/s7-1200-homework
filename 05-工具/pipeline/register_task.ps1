# Register S4U scheduled task running the TIA pipeline (fresh token, no logoff).
# Needs admin - launched via UAC. ASCII-only: Chinese path assembled from char codes.
$ErrorActionPreference = 'Stop'
$dirTools = '05-' + [char]0x5DE5 + [char]0x5177      # 05-gongju (tools)
$cmdPath  = 'D:\PLC\s7-1200-homework\' + $dirTools + '\pipeline\run_all.cmd'
$action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument ('/c "' + $cmdPath + '"')
$principal = New-ScheduledTaskPrincipal -UserId 'ccwin\45110' -LogonType S4U -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 2)
Register-ScheduledTask -TaskName 'TiaPipeline45110' -Action $action -Principal $principal -Settings $settings -Force | Out-Null
Write-Host 'TASK_REGISTERED_OK'
Write-Host ('action: ' + $cmdPath)
