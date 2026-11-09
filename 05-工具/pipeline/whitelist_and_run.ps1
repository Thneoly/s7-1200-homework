# 把 powershell.exe 加入 TIA Openness 18.0 白名单(HKLM, 需管理员) — 由 UAC 提升
$ErrorActionPreference = 'Stop'
$exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = [Convert]::ToBase64String($sha.ComputeHash([System.IO.File]::ReadAllBytes($exe)))
$fi = Get-Item $exe
$dm = $fi.LastWriteTimeUtc.ToString('yyyy/MM/dd HH:mm:ss.fff')
$keyPath = 'SOFTWARE\Siemens\Automation\Openness\18.0\Whitelist\powershell.exe\Entry'
$base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
$key = $base.CreateSubKey($keyPath, $true)
$key.SetValue('Path', $exe)
$key.SetValue('DateModified', $dm)
$key.SetValue('FileHash', $hash)
$key.Close()
Write-Host "WHITELIST_OK path=$exe dm=$dm"
