# All-in-one: retrieve zap18 -> inventory -> delete Main -> import SCL -> generate -> compile -> save.
# Single TIA session. ASCII-only. Self-kills at end (Openness leaves RPC threads that
# block normal process exit, and even Environment.Exit deadlocks in DLL detach).
# NOTE: this file must stay ASCII-only (PS 5.1 reads BOM-less files as GBK).
# Chinese dir names are assembled from char codes to keep the source ASCII.
$ErrorActionPreference = 'Stop'
$dll = 'D:\Program Files\Siemens\Automation\Portal V18\PublicAPI\V18\Siemens.Engineering.dll'
[void][System.Reflection.Assembly]::LoadFrom($dll)

$root      = 'D:\PLC\s7-1200-homework\04-' + [char]0x5DE5 + [char]0x7A0B + '\hmi-demo'

$workDir  = Join-Path $root 'pipeline'
$zapAscii = Join-Path $workDir 'HydTemplate.zap18'
$target   = Join-Path $root 'project'
$scl      = Join-Path $root 'HydControl_HMI.scl'

if (-not (Test-Path $zapAscii)) { throw "archive copy not found: $zapAscii" }
if (-not (Test-Path $scl))      { throw "scl not found: $scl" }
# [1b] BOM check: TIA needs UTF-8 BOM or Chinese comments import as mojibake
$sclBytes = [System.IO.File]::ReadAllBytes($scl)
if (-not ($sclBytes.Length -ge 3 -and $sclBytes[0] -eq 0xEF -and $sclBytes[1] -eq 0xBB -and $sclBytes[2] -eq 0xBF)) {
    throw 'SCL missing UTF-8 BOM - Chinese comments would be garbled in TIA'
}
Write-Host ("[1] archive: $zapAscii (" + (Get-Item $zapAscii).Length + " bytes), scl: $scl")
if (-not (Test-Path (Join-Path $root $dirProj))) { New-Item -ItemType Directory (Join-Path $root $dirProj) | Out-Null }
if (Test-Path $target) {
    Write-Host "[1a] cleaning target: $target"
    Remove-Item -Recurse -Force $target
}
New-Item -ItemType Directory $target | Out-Null

Write-Host "[2] starting headless TIA Portal..."
$tia = New-Object Siemens.Engineering.TiaPortal([Siemens.Engineering.TiaPortalMode]::WithoutUserInterface)

Write-Host "[3] retrieving archive..."
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$fi = New-Object System.IO.FileInfo($zapAscii)
$di = New-Object System.IO.DirectoryInfo($target)
$proj = $tia.Projects.Retrieve($fi, $di)
$sw.Stop()
$ap18Path = $proj.Path
Write-Host ("    retrieved in " + [int]$sw.Elapsed.TotalSeconds + "s -> " + $ap18Path)
Set-Content -Path (Join-Path $workDir 'ap18_path.txt') -Value $ap18Path -Encoding ASCII

# enable "support simulation during block compilation" (classic S7-PLCSIM refuses
# to load blocks compiled without simulation code)
try {
    if (-not $proj.IsSimulationDuringBlockCompilationEnabled) {
        $proj.IsSimulationDuringBlockCompilationEnabled = $true
        Write-Host "    sim support: SET to true"
    } else {
        Write-Host "    sim support: already true"
    }
} catch {
    Write-Host ("    sim support SET FAILED - enable manually: project properties -> Blocks: " + $_.Exception.Message)
}

# V18 pattern: GetService[SoftwareContainer]() then .Software is the PlcSoftware
$device = $proj.Devices[0]
Write-Host ("[4] device: " + $device.Name + " / " + $device.TypeIdentifier)
$gsSc = [Siemens.Engineering.HW.DeviceItem].GetMethod('GetService').MakeGenericMethod([Siemens.Engineering.HW.Features.SoftwareContainer])
$plc = $null
$plcItem = $null
foreach ($item in $device.Items) {
    $sc = $gsSc.Invoke($item, $null)
    if ($sc -and $sc.Software -and $sc.Software.GetType().FullName -eq 'Siemens.Engineering.SW.PlcSoftware') { $plc = $sc.Software; $plcItem = $item; break }
    foreach ($sub in $item.Items) {
        $sc2 = $gsSc.Invoke($sub, $null)
        if ($sc2 -and $sc2.Software -and $sc2.Software.GetType().FullName -eq 'Siemens.Engineering.SW.PlcSoftware') { $plc = $sc2.Software; $plcItem = $sub; break }
    }
    if ($plc) { break }
}
if (-not $plc) { throw "PLC software not found" }
Write-Host ("    PLC: " + $plc.Name + ", blocks=" + $plc.BlockGroup.Blocks.Count + ", types=" + $plc.TypeGroup.Types.Count)

$main = $plc.BlockGroup.Blocks.Find('Main')
if ($main) {
    Write-Host "[5] deleting template Main [OB1]..."
    $main.Delete()
} else {
    Write-Host "[5] Main not found (already deleted?)"
}

Write-Host "[6] creating external source from SCL..."
$src = $plc.ExternalSourceGroup.ExternalSources.CreateFromFile('HydControl', $scl)
Write-Host ("    source created: " + $src.Name)

Write-Host "[7] generating blocks from source..."
$genFailed = $false
try {
    $blocks = $src.GenerateBlocksFromSource()
    if ($blocks) { foreach ($b in $blocks) { Write-Host ("    generated: " + $b.Name) } }
    else { Write-Host "    (no return list)" }
} catch {
    $genFailed = $true
    Write-Host ("    GENERATE FAILED: " + $_.Exception.Message)
    $inner = $_.Exception.InnerException
    while ($inner) { Write-Host ("    inner: " + $inner.Message); $inner = $inner.InnerException }
}
Write-Host ("    block count now: " + $plc.BlockGroup.Blocks.Count)

$errCount = -1
$warnCount = 0
if (-not $genFailed) {
    Write-Host "[8] compiling..."
    $compResult = $null
    # V18: PLC_1 advertises ICompilable as a SERVICE (first entry in
    # GetServiceInfos). Get it via GetService[ICompilable](), then invoke
    # Compile() reflectively (explicit interface impl, PS cannot bind it).
    try {
        $ict = [Siemens.Engineering.Compiler.ICompilable]
        $gsIc = [Siemens.Engineering.HW.DeviceItem].GetMethod('GetService').MakeGenericMethod($ict)
        $ic = $gsIc.Invoke($plcItem, $null)
        if ($ic) { Write-Host ("    ICompilable service: " + $ic.GetType().FullName) }
        else { Write-Host "    ICompilable service is null" }
        if ($ic) { $compResult = $ict.GetMethod('Compile').Invoke($ic, $null) }
    } catch {
        Write-Host ("    compile path failed: " + $_.Exception.Message)
        $inner = $_.Exception.InnerException
        while ($inner) { Write-Host ("    inner: " + $inner.Message); $inner = $inner.InnerException }
    }
    $errCount = 0
    if ($compResult) {
        foreach ($m in $compResult.Messages) {
            Write-Host ("    [" + $m.Severity + "] " + $m.Path + " : " + $m.Text)
            if ([string]$m.Severity -match 'Error') { $errCount++ }
            if ([string]$m.Severity -match 'Warning') { $warnCount++ }
        }
    } else {
        Write-Host "    no compile result object - treating as failure"
        $errCount = 999
    }
    Write-Host ("    compile done: errors=$errCount warnings=$warnCount")
    if ($errCount -eq 0) {
        Write-Host "[9] saving project..."
        $proj.Save()
        Write-Host "[OK] ALL DONE - 0 errors"
    } else {
        Write-Host "[FAIL] $errCount compile errors (project NOT saved)"
    }
}

Write-Host "[10] disposing TIA and hard-exiting..."
try { $proj.Close() } catch {}
try { $tia.Dispose() } catch {}
Start-Sleep -Seconds 2
# [11] rename project to HydHMI_v1.0 (follow sibling naming; safe after Close)
try {
    $ap18 = Get-ChildItem -Path $target -Filter *.ap18 -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ap18 -and $ap18.BaseName -ne 'HydHMI_v1.0') {
        Rename-Item -Path $ap18.FullName -NewName 'HydHMI_v1.0.ap18' -Force
        Rename-Item -Path $ap18.DirectoryName -NewName 'HydHMI_v1.0' -Force
        Write-Host '    renamed -> HydHMI_v1.0'
    } else { Write-Host '    already named' }
} catch { Write-Host ('    rename failed (non-fatal): ' + $_.Exception.Message) }

[System.Diagnostics.Process]::GetCurrentProcess().Kill()
