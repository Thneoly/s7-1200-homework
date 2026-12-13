# AS2-13: final try - enum type for SetAttribute
$ErrorActionPreference = "Continue"
$dll = "D:\Program Files\Siemens\Automation\Portal V18\PublicAPI\V18\Siemens.Engineering.dll"
[void][System.Reflection.Assembly]::LoadFrom($dll)
$tia = New-Object Siemens.Engineering.TiaPortal([Siemens.Engineering.TiaPortalMode]::WithoutUserInterface)
$proj = $null
try {
  $proj = $tia.Projects.Open((New-Object System.IO.FileInfo("D:\PLC\s7-1200-homework\MySelf\PROFINET_Diag\PROFINET_Diag\PROFINET_Diag.ap18")))
  $gsNif = [Siemens.Engineering.HW.DeviceItem].GetMethod("GetService").MakeGenericMethod([Siemens.Engineering.HW.Features.NetworkInterface])
  $ni2 = $null
  foreach ($l1 in ($proj.Devices | Where-Object { $_.Name -eq "CPU_IODevice" }).Items) {
    foreach ($l2 in $l1.Items) {
      foreach ($l3 in $l2.Items) {
        try { $ni2 = $gsNif.Invoke($l3, $null) } catch {}
        if ($ni2) { break }
      }
      if ($ni2) { break }
    }
    if ($ni2) { break }
  }
  # try enum value directly
  $ioDevMode = [Siemens.Engineering.HW.InterfaceOperatingModes]::IoDevice
  Write-Host "mode value: $ioDevMode"
  try {
    $ni2.SetAttribute("InterfaceOperatingMode", $ioDevMode)
    Write-Host "SetAttribute(enum) OK: $($ni2.GetAttribute("InterfaceOperatingMode"))"
  } catch {
    Write-Host "FAIL: $($_.Exception.Message)"
  }
  # try IoControllers removal (maybe changing from controller to device requires removing IoController)
  Write-Host "IoControllers on IODevice: $($ni2.IoControllers.Count)"
  foreach ($ioc in $ni2.IoControllers) {
    Write-Host "  IoController: $($ioc.Name)"
    try {
      $ioc.Delete()
      Write-Host "  deleted"
    } catch { Write-Host "  del FAIL: $($_.Exception.Message)" }
  }
  # after deletion, try setting mode again
  try {
    $ni2.InterfaceOperatingMode = $ioDevMode
    Write-Host "mode set after del: $($ni2.GetAttribute("InterfaceOperatingMode"))"
  } catch { Write-Host "FAIL after del: $($_.Exception.Message)" }
  Write-Host "IoConnectors: $($ni2.IoConnectors.Count)"
  $proj.Save()
  Write-Host "MODE_TRY_DONE"
} catch { Write-Host "EX: $($_.Exception.Message)" }
finally { if ($proj) { try { $proj.Close() } catch {} }; $tia.Dispose(); Start-Sleep 2; [System.Diagnostics.Process]::GetCurrentProcess().Kill() }