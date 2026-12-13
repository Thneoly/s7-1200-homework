# probe_hw.ps1 : list template device tree + catalog hints (ASCII only)
$ErrorActionPreference = "Continue"
$dll = "D:\Program Files\Siemens\Automation\Portal V18\PublicAPI\V18\Siemens.Engineering.dll"
[void][System.Reflection.Assembly]::LoadFrom($dll)
$root = "D:\PLC\s7-1200-homework"
$dirG = $root + "\04-" + [char]0x5DE5 + [char]0x7A0B
$dirGJ = $root + "\05-" + [char]0x5DE5 + [char]0x5177
$zap = Join-Path (Join-Path $dirGJ "pipeline") "HydTemplate.zap18"
$target = Join-Path $dirG "HW2probe"
if (Test-Path $target) { Remove-Item -Recurse -Force $target }
New-Item -ItemType Directory $target | Out-Null
$tia = New-Object Siemens.Engineering.TiaPortal([Siemens.Engineering.TiaPortalMode]::WithoutUserInterface)
$proj = $null
try {
  $proj = $tia.Projects.Retrieve((New-Object System.IO.FileInfo($zap)), (New-Object System.IO.DirectoryInfo($target)))
  try { $proj.IsSimulationDuringBlockCompilationEnabled = $true } catch {}
  Write-Host "PROJECT_OK devices=$($proj.Devices.Count)"
  function Walk($items, $depth) {
    foreach ($it in $items) {
      $id = ""
      try { $id = $it.TypeIdentifier } catch {}
      $pos = ""
      try { $pos = $it.PositionNumber } catch {}
      Write-Host (("  " * $depth) + "ITEM " + $it.Name + " | type=" + $id + " | pos=" + $pos)
      $t = $it.GetType().FullName
      Write-Host (("  " * $depth) + "  class=" + $t)
      Walk $it.Items ($depth + 1)
    }
  }
  foreach ($d in $proj.Devices) {
    Write-Host ("DEVICE " + $d.Name + " | type=" + $d.TypeIdentifier)
    Walk $d.Items 1
  }
  # UDT list + system constants (HW_ types) in PLC tag table
  $gsSc = [Siemens.Engineering.HW.DeviceItem].GetMethod("GetService").MakeGenericMethod([Siemens.Engineering.HW.Features.SoftwareContainer])
  function FindPlc($items) {
    foreach ($it in $items) {
      $sc = $gsSc.Invoke($it, $null)
      if ($sc -and $sc.Software -and $sc.Software.GetType().FullName -eq "Siemens.Engineering.SW.PlcSoftware") { return $sc.Software }
      $r = FindPlc $it.Items
      if ($r) { return $r }
    }
    return $null
  }
  $plc = $null
  foreach ($d in $proj.Devices) { $plc = FindPlc $d.Items; if ($plc) { break } }
  if ($plc) {
    Write-Host "PLC " $plc.Name
    foreach ($tg in $plc.TagTableGroup.TagTables) {
      Write-Host ("TAGTABLE " + $tg.Name + " tags=" + $tg.Tags.Count)
      foreach ($tg2 in $tg.Tags) { Write-Host ("  TAG " + $tg2.Name + " : " + $tg2.DataTypeName) }
    }
    Write-Host "SYSTEMCONST:"
    foreach ($c in $plc.SystemConstants) { Write-Host ("  SYS " + $c.Name + " : " + $c.TypeName) }
  }
  # master compiler dictionary: known device types from catalog
  Write-Host "--- master data ---"
  try {
    $md = $tia.MasterData
    Write-Host ("MASTERDATA " + $md.GetType().FullName)
  } catch { Write-Host ("MD_ERR " + $_.Exception.Message) }
} catch { Write-Host ("EX: " + $_.Exception.Message) }
finally {
  if ($proj) { try { $proj.Close() } catch {} }
  $tia.Dispose()
  Start-Sleep 2
  [System.Diagnostics.Process]::GetCurrentProcess().Kill()
}