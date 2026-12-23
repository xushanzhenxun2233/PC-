#requires -Version 5.1
<#
  内存减负工具（精简版）
  ------------------------------------------------------------
  两种模式：
    普通减负：只保留 手机互联软件 / 远控软件 / 杀毒软件 / 系统与驱动组件，
              其他第三方软件（含壁纸引擎、模拟器、未选中的远控/杀毒）永久关闭。
    游戏模式：只保留杀毒软件，其余（含远控、手机互联、壁纸、游戏平台等）
              全部临时关闭，记录到 state.json，下次登录自动恢复。

  远控白名单：ToDesk、向日葵 AweSun、UU远程（GameViewer）、TeamViewer、
              AnyDesk、RustDesk 等；同类多个时让你选保留哪个（回车=全保留）。
  手机互联（OPPO 互联、Apple 移动设备、华为 HiSuite、小米、vivo、三星、
  爱思助手、adb 等）：临时关闭，下次登录自动恢复。

  用法：双击 内存减负工具.exe（自动申请管理员权限）
  命令行：ram-tool.ps1 -Mode Game / -Mode Normal / -DryRun
  登录自动恢复：计划任务调用 powershell -File ram-tool.ps1 -Restore
#>
param(
  [switch]$Restore,
  [switch]$DryRun,
  [ValidateSet('Normal','Game')]
  [string]$Mode = ''
)

$ErrorActionPreference = 'Continue'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$stateFile = Join-Path $scriptDir 'state.json'
$logFile = Join-Path $scriptDir 'restore.log'
$AutoRestoreTask = 'RamCleaner-AutoRestore'

# ================= 白名单产品目录 =================
# Kind: Remote=远控 / AV=杀毒 / Phone=手机互联（临时关闭，重启自动恢复）
$Products = @(
  # --- 远控 ---
  @{ Kind='Remote'; Name='ToDesk';               Pat=@('*ToDesk*') },
  @{ Kind='Remote'; Name='向日葵（AweSun）';     Pat=@('*AweSun*','*Sunlogin*','*Oray\*','*向日葵*') },
  @{ Kind='Remote'; Name='UU远程';               Pat=@('*UU远程*','*UURemote*','*UU Remote*','*NetEase\UU*','*uu_remote*','*UURemoteService*','*GameViewer*','*\UU\*') },
  @{ Kind='Remote'; Name='TeamViewer';           Pat=@('*TeamViewer*') },
  @{ Kind='Remote'; Name='AnyDesk';              Pat=@('*AnyDesk*') },
  @{ Kind='Remote'; Name='RustDesk';             Pat=@('*RustDesk*') },
  @{ Kind='Remote'; Name='Parsec';               Pat=@('*Parsec*') },
  @{ Kind='Remote'; Name='Splashtop';            Pat=@('*Splashtop*') },
  @{ Kind='Remote'; Name='VNC';                  Pat=@('*TightVNC*','*RealVNC*','*UltraVNC*','*\VNC\*','*winvnc*','*tvnserver*') },
  @{ Kind='Remote'; Name='EasyConnect（深信服）'; Pat=@('*Sangfor*','*EasyConnect*') },
  # --- 杀毒 ---
  @{ Kind='AV'; Name='卡巴斯基';                 Pat=@('*Kaspersky*','*\avp.exe','*avpui*') },
  @{ Kind='AV'; Name='火绒';                     Pat=@('*Huorong*','*火绒*','*HipsTray*','*HipsDaemon*','*usysdiag*','*sysdiag*') },
  @{ Kind='AV'; Name='360安全卫士/杀毒';         Pat=@('*360Safe*','*\360\*','*360sd*','*360tray*','*ZhuDongFangYu*') },
  @{ Kind='AV'; Name='腾讯电脑管家';             Pat=@('*QQPCMgr*','*电脑管家*','*QQPCRTP*','*QQPCTray*') },
  @{ Kind='AV'; Name='McAfee';                   Pat=@('*McAfee*') },
  @{ Kind='AV'; Name='Norton';                   Pat=@('*Norton*') },
  @{ Kind='AV'; Name='ESET';                     Pat=@('*ESET*','*ekrn*','*egui*') },
  @{ Kind='AV'; Name='Bitdefender';              Pat=@('*Bitdefender*') },
  @{ Kind='AV'; Name='Avast';                    Pat=@('*Avast*','*avastui*') },
  @{ Kind='AV'; Name='AVG';                      Pat=@('*AVG\*','*avgui*') },
  @{ Kind='AV'; Name='Malwarebytes';             Pat=@('*Malwarebytes*') },
  @{ Kind='AV'; Name='Trend Micro';              Pat=@('*Trend Micro*','*TrendMicro*') },
  @{ Kind='AV'; Name='金山毒霸';                 Pat=@('*Kingsoft*','*金山毒霸*','*kxetray*','*kxescore*') },
  @{ Kind='AV'; Name='瑞星';                     Pat=@('*Rising*','*瑞星*') },
  # --- 手机互联 / 手机助手（临时关闭，重启登录后自动恢复） ---
  @{ Kind='Phone'; Name='OPPO 互联';             Pat=@('*Oppo Connect*','*O+Connect*','*Oplus*','*OppoConnect*','*devicespace*','*com.oplus*') },
  @{ Kind='Phone'; Name='Apple 移动设备';        Pat=@('*Apple Mobile Device*','*AppleMobileDevice*','*usbmuxd*','*iPod Service*','*Mobile Device Support*') },
  @{ Kind='Phone'; Name='华为 HiSuite';          Pat=@('*HiSuite*','*HuaweiHiSuite*') },
  @{ Kind='Phone'; Name='小米手机助手';          Pat=@('*MiPhone*','*Xiaomi*','*MiAssistant*','*小米*') },
  @{ Kind='Phone'; Name='vivo 手机助手';         Pat=@('*vivo*','*vphone*') },
  @{ Kind='Phone'; Name='三星手机驱动';          Pat=@('*Samsung USB*','*SAMSUNG Mobile*','*SamsungMobile*','*ss_conn*') },
  @{ Kind='Phone'; Name='手机助手/刷机工具';     Pat=@('*i4Tools*','*爱思*','*手机助手*','*手机驱动*','*scrcpy*','*Escrcpy*','*\adb.exe','*fastboot*','*豌豆荚*','*应用宝*') }
)

# 驱动 / 外设 / 系统厂商组件路径（保留）
$KeepPathPatterns = @(
  '*\AMD\*','*AMD\CNext*','*Radeon*','*Realtek*','*\Intel\*','*NVIDIA*','*Dolby*','*DTS\*','*DTSAPO*','*WavesSys*','*Nahimic*',
  '*Logitech*','*LGHUB*','*lghub*','*Razer*','*Corsair*','*SteelSeries*','*\HP\*','*OMEN*','*\Dell\*','*Lenovo*',
  '*Synaptics*','*ELAN*','*Conexant*','*CxAudio*','*Creative\*','*Windows Defender*','*Microsoft Security*',
  '*\Siemens\*','*Siemens*','*Automation License Manager*','*SIMATIC*','*PLCSIM*','*WinCC*','*TIA Portal*','*STEP 7*','*ALMService*','*almlogin*','*almapp*'
)

# 兜底保护：只要名称 / 路径 / 描述命中这些关键词，即使不在 $Products 白名单里，
# 也一律按"疑似远控"跳过，绝不停用、绝不结束进程（防止品牌改名 / 换壳被误杀）。
$RemoteGuardPatterns = @(
  '*ToDesk*','*AweSun*','*Sunlogin*','*Oray*','*向日葵*','*远程控制*','*远程协助*','*远程桌面*',
  '*UURemote*','*UU远程*','*uu_remote*','*GameViewer*','*TeamViewer*','*AnyDesk*',
  '*RustDesk*','*Parsec*','*Splashtop*','*TightVNC*','*RealVNC*','*UltraVNC*','*winvnc*','*tvnserver*',
  '*Sangfor*','*EasyConnect*','*AnyViewer*','*AirDroid*','*DeskIn*','*ZohoAssist*','*GoToAssist*',
  '*LogMeIn*','*remoting_host*','*向日葵*','*NetEase\UU*','*\UU\*'
)

# 授权 / 许可相关保护：只要名称、路径、显示名命中这些关键词，任何模式都不停用、不结束进程
$LicenseGuardPatterns = @(
  '*FlexNet*','*FlexLM*','*Flexera*','*lmgrd*','*lmadmin*','*lmutil*','*LicenseServer*','*License Server*',
  '*Sentinel*','*HASP*','*hasplms*','*aksdf*','*spnsrvnt*','*SafeNet*','*CodeMeter*','*Wibu*','*WibuKey*',
  '*lservnt*','*RLM*','*Reprise*','*License Manager*','*Licensing*','*LicenseService*','*License Service*',
  '*AdskLicensing*','*Autodesk Desktop Licensing*','*AGMService*','*Adobe Genuine*','*MathWorks*',
  '*NILicense*','*nilmservice*','*osppsvc*','*ClickToRunSvc*','*OfficeSoftwareProtection*',
  '*授权*','*许可*','*加密锁*','*加密狗*','*dongle*'
)

# 永远清理（任何模式都永久关闭、不随游戏模式恢复；MuMu 模拟器/远程一律不要）
$AlwaysRemovePatterns = @(
  '*MuMuRemote*','*MuMuPlayer*','*MuMu\nx_main*','*\Netease\MuMu\*','*MuMu模拟器*'
)

# 进程名（系统 / 自身，永不结束）
$KeepProcessNames = @(
  'explorer','dwm','Taskmgr','powershell','pwsh','cmd','conhost','WindowsTerminal','OpenConsole','WorkBuddyAI*','sandbox-*','editor_sdk'
)

# 系统自带商店应用包前缀（保留）
$KeepAppPackagePrefixes = @(
  'Microsoft.Windows','MicrosoftWindows.','Microsoft.GamingApp','Microsoft.Xbox','Microsoft.StartExperiencesApp','Microsoft.YourPhone',
  'Microsoft.SecHealthUI','Microsoft.MicrosoftOfficeHub','MicrosoftCorporationII.','Microsoft.StorePurchaseApp',
  'Microsoft.DesktopAppInstaller','Microsoft.WindowsTerminal','Microsoft.BingWeather','Microsoft.BingNews'
)

$script:AllProducts = $Products

# ================= 基础函数 =================
function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not $Restore -and -not $DryRun -and -not (Test-Admin)) {
  try {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argList = @('-NoProfile','-ExecutionPolicy','Bypass','-NoExit','-File',"`"$PSCommandPath`"")
    if ($DryRun) { $argList += '-DryRun' }
    Start-Process -FilePath $psExe -Verb RunAs -ArgumentList $argList | Out-Null
  } catch {
    Write-Host '未获得管理员权限，已取消。' -ForegroundColor Yellow
    Start-Sleep -Seconds 2
  }
  exit
}

function Write-Log([string]$msg) {
  try {
    Add-Content -LiteralPath $logFile -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8
  } catch { }
}

function Register-AutoRestore {
  $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Restore"
  $user = "$env:USERDOMAIN\$env:USERNAME"
  $act = New-ScheduledTaskAction -Execute $psExe -Argument $arg
  $trg = New-ScheduledTaskTrigger -AtLogOn -User $user
  $prn = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
  $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
  Register-ScheduledTask -TaskPath '\' -TaskName $AutoRestoreTask -Action $act -Trigger $trg -Principal $prn -Settings $set -Force | Out-Null
}

function Unregister-AutoRestore {
  $t = Get-ScheduledTask -TaskPath '\' -TaskName $AutoRestoreTask -ErrorAction SilentlyContinue
  if ($t) { Unregister-ScheduledTask -TaskPath '\' -TaskName $AutoRestoreTask -Confirm:$false -ErrorAction SilentlyContinue }
}

function New-State {
  return @{ Services = @(); Tasks = @(); RunEntries = @(); AppStartup = @() }
}

function Load-State {
  if (Test-Path -LiteralPath $stateFile) {
    try {
      $raw = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
      $s = New-State
      if ($raw.Services)   { $s.Services   = @($raw.Services) }
      if ($raw.Tasks)      { $s.Tasks      = @($raw.Tasks) }
      if ($raw.RunEntries) { $s.RunEntries = @($raw.RunEntries) }
      if ($raw.AppStartup) { $s.AppStartup = @($raw.AppStartup) }
      return $s
    } catch { }
  }
  return (New-State)
}

function Save-State($s) {
  try {
    $json = $s | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($stateFile, $json, (New-Object System.Text.UTF8Encoding($false)))
  } catch { }
}

function Open-RunKey([string]$hive, [bool]$writable) {
  if ($hive -eq 'HKCU') { $root = [Microsoft.Win32.Registry]::CurrentUser }
  else { $root = [Microsoft.Win32.Registry]::LocalMachine }
  try {
    return $root.OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Run', $writable)
  } catch {
    if ($writable) {
      try { return $root.OpenSubKey('Software\Microsoft\Windows\CurrentVersion\Run', $false) } catch { return $null }
    }
    return $null
  }
}

# 非阻塞 停 / 启 服务（绝不卡死）
function Stop-ServiceSafe([string]$name) {
  try {
    $esc = $name.Replace("'", "''")
    $filter = "Name='{0}'" -f $esc
    $svc = Get-CimInstance -ClassName Win32_Service -Filter $filter -ErrorAction Stop
    if (-not $svc) { return $false }
    if ($svc.State -eq 'Stopped') { return $true }
    $r = Invoke-CimMethod -InputObject $svc -MethodName StopService -ErrorAction Stop
    if ($null -eq $r -or $r.ReturnValue -ne 0) { return $false }
    $deadline = (Get-Date).AddSeconds(3)
    while ((Get-Date) -lt $deadline) {
      Start-Sleep -Milliseconds 400
      $st = $null
      try { $st = (Get-CimInstance -ClassName Win32_Service -Filter $filter -ErrorAction SilentlyContinue).State } catch { }
      if (-not $st -or $st -eq 'Stopped') { break }
    }
    return $true
  } catch { return $false }
}

function Start-ServiceSafe([string]$name) {
  try {
    $esc = $name.Replace("'", "''")
    $svc = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $esc) -ErrorAction Stop
    if (-not $svc) { return }
    if ($svc.State -eq 'Running') { return }
    Invoke-CimMethod -InputObject $svc -MethodName StartService -ErrorAction Stop | Out-Null
  } catch { }
}

function Test-KeepPath([string]$path) {
  if (-not $path) { return $false }
  $p = $path.Trim().Trim('"')
  if ($p -notmatch '^[A-Za-z]:\\') { return $true }
  $wa = '\Program Files\WindowsApps\'
  $idx = $p.IndexOf($wa, [System.StringComparison]::OrdinalIgnoreCase)
  if ($idx -ge 0) {
    $pkg = $p.Substring($idx + $wa.Length).Split('\')[0]
    foreach ($pre in $KeepAppPackagePrefixes) {
      if ($pkg.StartsWith($pre, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
  }
  if ($p -like "$env:SystemRoot\*") { return $true }
  foreach ($pat in $KeepPathPatterns) { if ($p -like $pat) { return $true } }
  return $false
}

function Test-KeepName([string]$name, [string[]]$patterns) {
  if (-not $name) { return $false }
  foreach ($pat in $patterns) { if ($name -like $pat) { return $true } }
  return $false
}

function Test-RemoteGuard([string[]]$texts) {
  foreach ($t in $texts) {
    if (-not $t) { continue }
    foreach ($pat in $RemoteGuardPatterns) {
      if ($t -like $pat) { return $true }
    }
  }
  return $false
}

function Test-LicenseGuard([string[]]$texts) {
  foreach ($t in $texts) {
    if (-not $t) { continue }
    foreach ($pat in $LicenseGuardPatterns) {
      if ($t -like $pat) { return $true }
    }
  }
  return $false
}

function Test-AlwaysRemove([string[]]$texts) {
  foreach ($t in $texts) {
    if (-not $t) { continue }
    foreach ($pat in $AlwaysRemovePatterns) {
      if ($t -like $pat) { return $true }
    }
  }
  return $false
}

function Get-ExeFromCommand([string]$cmd) {
  if (-not $cmd) { return '' }
  $c = $cmd.Trim()
  if ($c.StartsWith('"')) {
    $end = $c.IndexOf('"', 1)
    if ($end -gt 1) { return $c.Substring(1, $end - 1) }
  }
  $m = [regex]::Match($c, '^(.+?\.(?:exe|com|bat|cmd|vbs|ps1|scr))(?:\s|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
  if ($m.Success) { return $m.Groups[1].Value }
  return ($c -split '\s+')[0]
}

function Get-AncestorPids {
  $set = @{}
  try {
    $procs = Get-CimInstance Win32_Process -ErrorAction Stop | Select-Object ProcessId, ParentProcessId
    $map = @{}
    foreach ($p in $procs) { $map[[int]$p.ProcessId] = [int]$p.ParentProcessId }
    $cur = $PID
    while ($map.ContainsKey($cur) -and $map[$cur] -ne 0 -and -not $set.ContainsKey($cur)) {
      $set[$cur] = $true
      $cur = $map[$cur]
    }
  } catch { }
  return $set
}

function Get-Product([string[]]$texts) {
  foreach ($prod in $script:AllProducts) {
    foreach ($t in $texts) {
      if (-not $t) { continue }
      foreach ($pat in $prod.Pat) {
        if ($t -like $pat) { return $prod }
      }
    }
  }
  return $null
}

function Get-AvExtraProducts {
  $list = @()
  try {
    $avs = Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop
    foreach ($av in $avs) {
      $exe = [string]$av.pathToSignedProductExe
      if (-not $exe) { continue }
      $exe = $exe.Trim().Trim('"')
      $dir = Split-Path -Parent $exe
      if (-not $dir) { continue }
      if ($dir -like "$env:SystemRoot\*") { continue }
      $disp = [string]$av.displayName
      if (-not $disp) { $disp = Split-Path -Leaf $dir }
      $list += @{ Kind='AV'; Name=$disp; Pat=@(($dir + '\*')) }
    }
  } catch { }
  return $list
}

function Has-Item($arr, [string]$prop, [string]$val) {
  foreach ($x in $arr) { if ([string]$x.$prop -eq $val) { return $true } }
  return $false
}

# ================= 扫描 =================
function Get-Snapshot {
  $snap = @{ Services=@(); Tasks=@(); RunEntries=@(); AppStartups=@(); Processes=@(); ServicePids=@{} }

  # 1) 服务（所有进程型服务，用于识别产品和后续清理）
  $svcList = @()
  try { $svcList = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue } catch { }
  foreach ($s in $svcList) {
    if (-not $s.PathName) { continue }
    if ($s.ServiceType -and ($s.ServiceType -notmatch 'Process')) { continue }
    $exe = Get-ExeFromCommand ([string]$s.PathName)
    $prod = Get-Product @($exe, [string]$s.PathName, [string]$s.Name, [string]$s.DisplayName)
    $mb = 0
    if ($s.ProcessId -and [int]$s.ProcessId -gt 0) {
      $snap.ServicePids[[int]$s.ProcessId] = $true
      $pr = Get-Process -Id ([int]$s.ProcessId) -ErrorAction SilentlyContinue
      if ($pr) { $mb = [math]::Round($pr.WorkingSet64 / 1MB, 0) }
    }
    $snap.Services += [pscustomobject]@{ Name=[string]$s.Name; DisplayName=[string]$s.DisplayName; PathName=[string]$s.PathName; Exe=$exe; StartMode=[string]$s.StartMode; State=[string]$s.State; Pid=[int]$s.ProcessId; MB=$mb; Product=$prod }
  }

  # 2) 非 Microsoft 计划任务
  $tasks = @()
  try { $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.TaskName -ne $AutoRestoreTask }) } catch { }
  foreach ($t in $tasks) {
    $exes = @($t.Actions | ForEach-Object { $_.Execute } | Where-Object { $_ })
    if ($exes.Count -eq 0) { continue }
    $exeList = @()
    $argText = ''
    foreach ($a in $t.Actions) {
      if ($a.Execute) { $exeList += (Get-ExeFromCommand ([string]$a.Execute)) }
      try { $argText += ' ' + [string]$a.Arguments } catch { }
    }
    $prod = Get-Product (@($exeList) + @([string]$t.TaskName) + @($argText))
    $snap.Tasks += [pscustomobject]@{ TaskPath=[string]$t.TaskPath; TaskName=[string]$t.TaskName; State=$t.State.ToString(); Exes=$exeList; Product=$prod }
  }

  # 3) 商店应用启动任务
  $root = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
  foreach ($pkg in (Get-ChildItem $root -ErrorAction SilentlyContinue)) {
    $pkgName = $pkg.PSChildName
    $isKeep = $false
    foreach ($pre in $KeepAppPackagePrefixes) {
      if ($pkgName.StartsWith($pre, [System.StringComparison]::OrdinalIgnoreCase)) { $isKeep = $true }
    }
    if ($isKeep) { continue }
    foreach ($sub in (Get-ChildItem $pkg.PSPath -ErrorAction SilentlyContinue)) {
      $st = (Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction SilentlyContinue).State
      if ($null -ne $st -and [int]$st -eq 1) {
        $prod = Get-Product @($pkgName, [string]$sub.PSChildName)
        $snap.AppStartups += [pscustomobject]@{ Path=$sub.PSPath; Name=($pkgName.Split('_')[0] + '\' + $sub.PSChildName); State=[int]$st; Product=$prod }
      }
    }
  }

  # 4) 开机自启项（HKCU / HKLM 的 Run）
  foreach ($hive in @('HKCU','HKLM')) {
    $rk = Open-RunKey $hive $false
    if (-not $rk) { continue }
    foreach ($n in @($rk.GetValueNames())) {
      try {
        $v = $rk.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $v) { $v = $rk.GetValue($n) }
        if ($null -eq $v) { continue }
        $exe = Get-ExeFromCommand ([string]$v)
        $prod = Get-Product @($exe, [string]$v, [string]$n)
        $snap.RunEntries += [pscustomobject]@{ Hive=$hive; Name=[string]$n; Value=[string]$v; Kind=$rk.GetValueKind($n).ToString(); Exe=$exe; Product=$prod }
      } catch { }
    }
    $rk.Close()
  }

  # 5) 进程（有窗口的不杀，但参与产品识别）
  $anc = Get-AncestorPids
  $all = @()
  try { $all = @(Get-Process -ErrorAction SilentlyContinue) } catch { }
  $procByPid = @{}
  foreach ($w in $all) { $procByPid[[int]$w.Id] = $w }
  $ppidMap = @{}
  try { foreach ($cp in (Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Select-Object ProcessId, ParentProcessId)) { $ppidMap[[int]$cp.ProcessId] = [int]$cp.ParentProcessId } } catch { }
  foreach ($pr in $all) {
    $id = [int]$pr.Id
    if ($anc.ContainsKey($id)) { continue }
    if ($snap.ServicePids.ContainsKey($id)) { continue }
    $p = $null
    try { $p = $pr.Path } catch { }
    if (-not $p) { continue }
    $prod = Get-Product @($p, [string]$pr.ProcessName)
    # WebView2 子进程：若父进程是白名单产品（远控/杀毒/手机互联）或 WorkBuddy 自己，则跟随父进程，不误杀
    if ([string]$pr.ProcessName -eq 'msedgewebview2') {
      $cur = $id; $guard = 0; $inherited = $null; $ownedByWb = $false
      while ($ppidMap.ContainsKey($cur) -and $guard -lt 6) {
        $cur = $ppidMap[$cur]; $guard++
        $par = $procByPid[$cur]
        if (-not $par) { break }
        if ([string]$par.ProcessName -like 'WorkBuddyAI*') { $ownedByWb = $true; break }
        if (@('SearchHost','StartMenuExperienceHost','ShellExperienceHost','TextInputHost','LockApp','ApplicationFrameHost') -contains [string]$par.ProcessName) { $ownedByWb = $true; break }
        if ([string]$par.ProcessName -ne 'msedgewebview2') {
          $pp = $null
          try { $pp = $par.Path } catch { }
          $inherited = Get-Product @($pp, [string]$par.ProcessName)
          break
        }
      }
      if ($ownedByWb) { continue }
      if ($inherited) { $prod = $inherited }
    }
    $snap.Processes += [pscustomobject]@{ Id=$id; Name=[string]$pr.ProcessName; Path=[string]$p; MB=[math]::Round($pr.WorkingSet64 / 1MB, 0); HasWindow=($pr.MainWindowHandle -ne 0); Product=$prod }
  }

  return $snap
}

# ================= 选择保留的白名单产品 =================
function Select-KeepProducts($snap) {
  $keep = @{}
  $found = @{}
  $all = @()
  $all += $snap.Services
  $all += $snap.Tasks
  $all += $snap.RunEntries
  $all += $snap.AppStartups
  $all += $snap.Processes
  foreach ($item in $all) {
    if ($item.Product -and $item.Product.Kind -ne 'Phone') { $found[$item.Product.Name] = $true }
  }

  foreach ($kind in @('Remote','AV')) {
    $label = '远控软件'
    if ($kind -eq 'AV') { $label = '杀毒软件' }

    $cands = @()
    foreach ($prod in $script:AllProducts) {
      if ($prod.Kind -eq $kind -and $found.ContainsKey($prod.Name) -and ($cands -notcontains $prod.Name)) { $cands += $prod.Name }
    }
    if ($cands.Count -eq 0) {
      Write-Host ("  {0}：未检测到" -f $label) -ForegroundColor DarkGray
      continue
    }
    if ($cands.Count -eq 1) {
      $keep[$cands[0]] = $true
      Write-Host ("  {0}：{1}（保留）" -f $label, $cands[0]) -ForegroundColor Green
      continue
    }
    while ($true) {
      Write-Host ''
      Write-Host ("检测到多个{0}，请选择要保留的：" -f $label) -ForegroundColor Yellow
      for ($i = 0; $i -lt $cands.Count; $i++) { Write-Host ("   {0}. {1}" -f ($i + 1), $cands[$i]) }
      $ans = (Read-Host '输入编号（多个用逗号分隔，直接回车 = 全部保留）').Trim()
      if ($ans -eq '') {
        foreach ($c in $cands) { $keep[$c] = $true }
        break
      }
      $ok = $true
      $picked = @()
      foreach ($part in ($ans -split '[,，、\s]+')) {
        if (-not $part) { continue }
        $idx = 0
        if (-not [int]::TryParse($part, [ref]$idx) -or $idx -lt 1 -or $idx -gt $cands.Count) { $ok = $false; break }
        $picked += $cands[$idx - 1]
      }
      if (-not $ok -or $picked.Count -eq 0) { Write-Host '输入无效，请重新输入。' -ForegroundColor Red; continue }
      foreach ($p in $picked) { $keep[$p] = $true }
      break
    }
    $pickedText = @()
    foreach ($c in $cands) { if ($keep.ContainsKey($c)) { $pickedText += $c } }
    Write-Host ("  保留{0}：{1}" -f $label, ($pickedText -join '、')) -ForegroundColor Green
  }
  return $keep
}

# ================= 生成清理清单 =================
# Mode=Normal：保留 手机互联(临时关)/远控/杀毒，其余永久关闭
# Mode=Game  ：只保留杀毒，其余全部临时关闭（下次登录自动恢复）
function Build-Plan($snap, $keep, [string]$Mode = 'Normal') {
  $plan = @{
    SvcPermanent=@(); SvcTemp=@();
    TaskPermanent=@(); TaskTemp=@();
    RunPermanent=@(); RunTemp=@();
    AppPermanent=@(); AppTemp=@();
    ProcPermanent=@(); ProcTemp=@();
    GuardKept=@()
  }

  if ($Mode -eq 'Game') {
    foreach ($s in $snap.Services) {
      if ($s.StartMode -eq 'Disabled') { continue }
      if ($s.StartMode -ne 'Auto' -and $s.State -ne 'Running') { continue }
      if (Test-KeepPath $s.Exe) { continue }
      if (Test-LicenseGuard @($s.Exe, $s.PathName, $s.Name, $s.DisplayName)) { $plan.GuardKept += ("授权相关 服务 {0}（{1}）" -f $s.Name, $s.DisplayName); continue }
      if ($s.Product -and $s.Product.Kind -eq 'AV' -and $keep.ContainsKey($s.Product.Name)) { continue }
      if (Test-AlwaysRemove @($s.Exe, $s.PathName, $s.Name, $s.DisplayName)) { $plan.SvcPermanent += $s; continue }
      $plan.SvcTemp += $s
    }
    foreach ($t in $snap.Tasks) {
      if ($t.State -eq 'Disabled') { continue }
      $need = $false
      foreach ($e in $t.Exes) { if (-not (Test-KeepPath $e)) { $need = $true } }
      if (-not $need) { continue }
      if (Test-LicenseGuard (@($t.Exes) + @([string]$t.TaskName))) { $plan.GuardKept += ("授权相关 计划任务 {0}" -f $t.TaskName); continue }
      if ($t.Product -and $t.Product.Kind -eq 'AV' -and $keep.ContainsKey($t.Product.Name)) { continue }
      if (Test-AlwaysRemove (@($t.Exes) + @([string]$t.TaskName))) { $plan.TaskPermanent += $t; continue }
      $plan.TaskTemp += $t
    }
    foreach ($e in $snap.RunEntries) {
      if (Test-KeepPath $e.Exe) { continue }
      if (Test-LicenseGuard @($e.Exe, $e.Value, $e.Name)) { $plan.GuardKept += ("授权相关 开机自启 {0}\{1}" -f $e.Hive, $e.Name); continue }
      if ($e.Product -and $e.Product.Kind -eq 'AV' -and $keep.ContainsKey($e.Product.Name)) { continue }
      if (Test-AlwaysRemove @($e.Exe, $e.Value, $e.Name)) { $plan.RunPermanent += $e; continue }
      $plan.RunTemp += $e
    }
    foreach ($a in $snap.AppStartups) {
      if (Test-LicenseGuard @($a.Name)) { $plan.GuardKept += ("授权相关 应用启动 {0}" -f $a.Name); continue }
      if ($a.Product -and $a.Product.Kind -eq 'AV' -and $keep.ContainsKey($a.Product.Name)) { continue }
      if (Test-AlwaysRemove @($a.Name)) { $plan.AppPermanent += $a; continue }
      $plan.AppTemp += $a
    }
    foreach ($p in $snap.Processes) {
      if ($p.HasWindow) { continue }
      if (Test-KeepName $p.Name $KeepProcessNames) { continue }
      if (Test-KeepPath $p.Path) { continue }
      if (Test-LicenseGuard @($p.Path, $p.Name)) { $plan.GuardKept += ("授权相关 进程 {0}" -f $p.Name); continue }
      if ($p.Product -and $p.Product.Kind -eq 'AV' -and $keep.ContainsKey($p.Product.Name)) { continue }
      if (Test-AlwaysRemove @($p.Path, $p.Name)) { $plan.ProcPermanent += $p; continue }
      $plan.ProcTemp += $p
    }
    return $plan
  }

  foreach ($s in $snap.Services) {
    if ($s.StartMode -ne 'Auto') { continue }
    if (Test-KeepPath $s.Exe) { continue }
    if (Test-LicenseGuard @($s.Exe, $s.PathName, $s.Name, $s.DisplayName)) { $plan.GuardKept += ("授权相关 服务 {0}（{1}）" -f $s.Name, $s.DisplayName); continue }
    if ($s.Product) {
      if ($s.Product.Kind -eq 'Phone') { $plan.SvcTemp += $s; continue }
      if ($keep.ContainsKey($s.Product.Name)) { continue }
    } elseif (Test-RemoteGuard @($s.Exe, $s.PathName, $s.Name, $s.DisplayName)) {
      $plan.GuardKept += ("服务 {0}（{1}）" -f $s.Name, $s.DisplayName); continue
    }
    $plan.SvcPermanent += $s
  }

  foreach ($t in $snap.Tasks) {
    if ($t.State -eq 'Disabled') { continue }
    $need = $false
    foreach ($e in $t.Exes) { if (-not (Test-KeepPath $e)) { $need = $true } }
    if (-not $need) { continue }
    if (Test-LicenseGuard (@($t.Exes) + @([string]$t.TaskName))) { $plan.GuardKept += ("授权相关 计划任务 {0}" -f $t.TaskName); continue }
    if ($t.Product) {
      if ($t.Product.Kind -eq 'Phone') { $plan.TaskTemp += $t; continue }
      if ($keep.ContainsKey($t.Product.Name)) { continue }
    } elseif (Test-RemoteGuard (@($t.Exes) + @([string]$t.TaskName))) {
      $plan.GuardKept += ("计划任务 {0}" -f $t.TaskName); continue
    }
    $plan.TaskPermanent += $t
  }

  foreach ($e in $snap.RunEntries) {
    if (Test-KeepPath $e.Exe) { continue }
    if (Test-LicenseGuard @($e.Exe, $e.Value, $e.Name)) { $plan.GuardKept += ("授权相关 开机自启 {0}\{1}" -f $e.Hive, $e.Name); continue }
    if ($e.Product) {
      if ($e.Product.Kind -eq 'Phone') { $plan.RunTemp += $e; continue }
      if ($keep.ContainsKey($e.Product.Name)) { continue }
    } elseif (Test-RemoteGuard @($e.Exe, $e.Value, $e.Name)) {
      $plan.GuardKept += ("开机自启 {0}\{1}" -f $e.Hive, $e.Name); continue
    }
    $plan.RunPermanent += $e
  }

  foreach ($a in $snap.AppStartups) {
    if (Test-LicenseGuard @($a.Name)) { $plan.GuardKept += ("授权相关 应用启动 {0}" -f $a.Name); continue }
    if ($a.Product) {
      if ($a.Product.Kind -eq 'Phone') { $plan.AppTemp += $a; continue }
      if ($keep.ContainsKey($a.Product.Name)) { continue }
    } elseif (Test-RemoteGuard @($a.Name)) {
      $plan.GuardKept += ("应用启动 {0}" -f $a.Name); continue
    }
    $plan.AppPermanent += $a
  }

  foreach ($p in $snap.Processes) {
    if ($p.HasWindow) { continue }
    if (Test-KeepName $p.Name $KeepProcessNames) { continue }
    if (Test-KeepPath $p.Path) { continue }
    if (Test-LicenseGuard @($p.Path, $p.Name)) { $plan.GuardKept += ("授权相关 进程 {0}" -f $p.Name); continue }
    if ($p.Product) {
      if ($p.Product.Kind -eq 'Phone') { $plan.ProcTemp += $p; continue }
      if ($keep.ContainsKey($p.Product.Name)) { continue }
    } elseif (Test-RemoteGuard @($p.Path, $p.Name)) {
      $plan.GuardKept += ("进程 {0}" -f $p.Name); continue
    }
    $plan.ProcPermanent += $p
  }

  return $plan
}

function Show-Plan($plan, [string]$Mode = 'Normal') {
  Write-Host ''
  $permTotal = $plan.SvcPermanent.Count + $plan.TaskPermanent.Count + $plan.RunPermanent.Count + $plan.AppPermanent.Count + $plan.ProcPermanent.Count
  if ($Mode -ne 'Game' -or $permTotal -gt 0) {
  Write-Host '将永久关闭（不恢复）：' -ForegroundColor Yellow
  $any = $false
  if ($plan.SvcPermanent.Count -gt 0) {
    $any = $true
    $names = @($plan.SvcPermanent | ForEach-Object { $_.Name })
    Write-Host ("  服务 {0} 个：{1}" -f $plan.SvcPermanent.Count, ($names -join '、'))
  }
  if ($plan.TaskPermanent.Count -gt 0) {
    $any = $true
    $names = @($plan.TaskPermanent | ForEach-Object { $_.TaskName })
    Write-Host ("  计划任务 {0} 个：{1}" -f $plan.TaskPermanent.Count, ($names -join '、'))
  }
  if ($plan.RunPermanent.Count -gt 0) {
    $any = $true
    $names = @($plan.RunPermanent | ForEach-Object { $_.Hive + '\' + $_.Name })
    Write-Host ("  开机自启 {0} 个：{1}" -f $plan.RunPermanent.Count, ($names -join '、'))
  }
  if ($plan.AppPermanent.Count -gt 0) {
    $any = $true
    $names = @($plan.AppPermanent | ForEach-Object { $_.Name })
    Write-Host ("  应用启动 {0} 个：{1}" -f $plan.AppPermanent.Count, ($names -join '、'))
  }
  if ($plan.ProcPermanent.Count -gt 0) {
    $any = $true
    $names = @()
    foreach ($pg in ($plan.ProcPermanent | Group-Object Name)) {
      if ($pg.Count -gt 1) { $names += ($pg.Name + ' x' + $pg.Count) } else { $names += $pg.Name }
    }
    Write-Host ("  后台进程 {0} 个：{1}" -f $plan.ProcPermanent.Count, ($names -join '、'))
  }
  if (-not $any) { Write-Host '  （无）' -ForegroundColor DarkGray }
  if ($plan.GuardKept.Count -gt 0) {
    Write-Host ''
    Write-Host '受保护（远控 / 授权许可相关，不清理）：' -ForegroundColor Green
    foreach ($g in ($plan.GuardKept | Select-Object -Unique)) { Write-Host ("  {0}" -f $g) }
  }
  }

  Write-Host ''
  if ($Mode -eq 'Game') {
    Write-Host '游戏模式：将临时关闭以下全部项目（下次登录自动恢复）：' -ForegroundColor Yellow
  } else {
    Write-Host '将临时关闭（手机互联，重启登录后自动恢复）：' -ForegroundColor Yellow
  }
  $any2 = $false
  if ($plan.SvcTemp.Count -gt 0) {
    $any2 = $true
    $names = @($plan.SvcTemp | ForEach-Object { $_.Name })
    Write-Host ("  服务 {0} 个：{1}" -f $plan.SvcTemp.Count, ($names -join '、'))
  }
  if ($plan.TaskTemp.Count -gt 0) {
    $any2 = $true
    $names = @($plan.TaskTemp | ForEach-Object { $_.TaskName })
    Write-Host ("  计划任务 {0} 个：{1}" -f $plan.TaskTemp.Count, ($names -join '、'))
  }
  if ($plan.RunTemp.Count -gt 0) {
    $any2 = $true
    $names = @($plan.RunTemp | ForEach-Object { $_.Hive + '\' + $_.Name })
    Write-Host ("  开机自启 {0} 个：{1}" -f $plan.RunTemp.Count, ($names -join '、'))
  }
  if ($plan.AppTemp.Count -gt 0) {
    $any2 = $true
    $names = @($plan.AppTemp | ForEach-Object { $_.Name })
    Write-Host ("  应用启动 {0} 个：{1}" -f $plan.AppTemp.Count, ($names -join '、'))
  }
  if ($plan.ProcTemp.Count -gt 0) {
    $any2 = $true
    $names = @($plan.ProcTemp | ForEach-Object { $_.Name })
    $procLabel = '后台进程'
    if ($Mode -ne 'Game') { $procLabel = '手机相关进程' }
    Write-Host ("  {0} {1} 个：{2}" -f $procLabel, $plan.ProcTemp.Count, ($names -join '、'))
  }
  if (-not $any2) { Write-Host '  （无）' -ForegroundColor DarkGray }
}

# ================= 执行清理 =================
function Invoke-Clean {
  $script:AllProducts = @($Products) + @(Get-AvExtraProducts)
  $s = Load-State

  Write-Host ''
  Write-Host '========== 内存减负工具 ==========' -ForegroundColor Cyan
  Write-Host '  1. 普通减负：保留 手机互联 / 远控 / 杀毒，其余永久关闭'
  Write-Host '  2. 游戏模式：只保留杀毒，其余全部临时关闭（下次登录自动恢复）'
  Write-Host ''

  $m = $Mode
  if ($m -ne 'Normal' -and $m -ne 'Game') {
    $ansM = (Read-Host '请选择模式：输入 1 或 2（直接回车 = 1 普通减负）').Trim()
    if ($ansM -eq '2' -or $ansM -eq 'Game' -or $ansM -eq '游戏模式') { $m = 'Game' } else { $m = 'Normal' }
  }

  $snap = Get-Snapshot
  if ($m -eq 'Game') {
    Write-Host ''
    Write-Host '当前：游戏模式（只保留杀毒软件，其余临时关闭，下次登录自动恢复）' -ForegroundColor Cyan
    $keep = @{}
    $foundAv = @()
    foreach ($it in @($snap.Services) + @($snap.Tasks) + @($snap.RunEntries) + @($snap.AppStartups) + @($snap.Processes)) {
      if ($it.Product -and $it.Product.Kind -eq 'AV' -and ($foundAv -notcontains $it.Product.Name)) { $foundAv += $it.Product.Name }
    }
    foreach ($n in $foundAv) { $keep[$n] = $true }
    if ($foundAv.Count -gt 0) {
      Write-Host ("  保留杀毒软件：{0}" -f ($foundAv -join '、')) -ForegroundColor Green
    } else {
      Write-Host '  未检测到杀毒软件（将不做保留）' -ForegroundColor DarkGray
    }
  } else {
    Write-Host ''
    Write-Host '当前：普通减负（保留 手机互联 / 远控 / 杀毒；其余永久关闭）' -ForegroundColor Cyan
    $keep = Select-KeepProducts $snap
  }

  $plan = Build-Plan $snap $keep $m
  Show-Plan $plan $m

  $pending = $s.Services.Count + $s.Tasks.Count + $s.RunEntries.Count + $s.AppStartup.Count
  if ($pending -gt 0) {
    Write-Host ''
    Write-Host ("提示：上次临时关闭的 {0} 项将在下次登录时自动恢复。" -f $pending) -ForegroundColor DarkGray
  }

  if ($DryRun) {
    Write-Host ''
    Write-Host '（演练模式，未做任何修改）' -ForegroundColor Yellow
    return
  }

  Write-Host ''
  $ans = (Read-Host '按回车开始清理（输入 Q 取消）').Trim().ToUpper()
  if ($ans -eq 'Q') { Write-Host '已取消。' -ForegroundColor Yellow; return }

  $tempCount = $plan.SvcTemp.Count + $plan.TaskTemp.Count + $plan.RunTemp.Count + $plan.AppTemp.Count
  if ($tempCount -gt 0) {
    try {
      Register-AutoRestore
      Write-Host '  [就绪] 已登记下次登录自动恢复' -ForegroundColor DarkGray
    } catch {
      Write-Host "  [警告] 登记重启自动恢复失败：$($_.Exception.Message)" -ForegroundColor Yellow
    }
  }

  # ---- 临时关闭项（先记录再动手） ----
  foreach ($t in $plan.TaskTemp) {
    if (-not (Has-Item $s.Tasks 'TaskName' $t.TaskName)) {
      $s.Tasks += @{ TaskPath=$t.TaskPath; TaskName=$t.TaskName; State=$t.State }
      Save-State $s
    }
    try { Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null } catch { }
  }
  foreach ($a in $plan.AppTemp) {
    if (-not (Has-Item $s.AppStartup 'Path' $a.Path)) {
      $s.AppStartup += @{ Path=$a.Path; Name=$a.Name; State=$a.State }
      Save-State $s
    }
    try { Set-ItemProperty -LiteralPath $a.Path -Name State -Value 2 -ErrorAction Stop } catch { }
  }
  foreach ($e in $plan.RunTemp) {
    $exists = $false
    foreach ($x in $s.RunEntries) { if ($x.Hive -eq $e.Hive -and $x.Name -eq $e.Name) { $exists = $true } }
    if (-not $exists) {
      $s.RunEntries += @{ Hive=$e.Hive; Name=$e.Name; Value=$e.Value; Kind=$e.Kind }
      Save-State $s
    }
    $rk = Open-RunKey $e.Hive $true
    if ($rk) {
      try { $rk.DeleteValue($e.Name, $false) } catch { }
      $rk.Close()
    }
  }
  foreach ($sv in $plan.SvcTemp) {
    if (-not (Has-Item $s.Services 'Name' $sv.Name)) {
      $s.Services += @{ Name=$sv.Name; StartMode=$sv.StartMode; WasRunning=($sv.State -eq 'Running') }
      Save-State $s
    }
    if ($sv.State -eq 'Running') { [void](Stop-ServiceSafe $sv.Name) }
    & sc.exe config $sv.Name start= disabled | Out-Null
    Write-Host ("  [临时停用] {0}" -f $sv.Name) -ForegroundColor Green
  }

  # ---- 其他软件（永久关闭） ----
  $nPerm = 0
  foreach ($t in $plan.TaskPermanent) {
    try {
      Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null
      Write-Host ("  [停用] 计划任务 {0}" -f $t.TaskName) -ForegroundColor Gray
      $nPerm++
    } catch { }
  }
  foreach ($a in $plan.AppPermanent) {
    try {
      Set-ItemProperty -LiteralPath $a.Path -Name State -Value 2 -ErrorAction Stop
      Write-Host ("  [停用] 应用启动 {0}" -f $a.Name) -ForegroundColor Gray
      $nPerm++
    } catch { }
  }
  foreach ($e in $plan.RunPermanent) {
    $rk = Open-RunKey $e.Hive $true
    if (-not $rk) { continue }
    try {
      $rk.DeleteValue($e.Name, $false)
      Write-Host ("  [移除] 自启项 {0}\{1}" -f $e.Hive, $e.Name) -ForegroundColor Gray
      $nPerm++
    } catch { }
    $rk.Close()
  }
  foreach ($sv in $plan.SvcPermanent) {
    if ($sv.State -eq 'Running') { [void](Stop-ServiceSafe $sv.Name) }
    & sc.exe config $sv.Name start= disabled | Out-Null
    if ($LASTEXITCODE -eq 0) {
      Write-Host ("  [停用] 服务 {0}" -f $sv.Name) -ForegroundColor Gray
      $nPerm++
    } else {
      Write-Host ("  [跳过] 服务 {0}（系统拒绝修改，可能受保护）" -f $sv.Name) -ForegroundColor DarkGray
    }
  }

  $killed = 0
  $seen = @{}
  foreach ($p in (@($plan.ProcPermanent) + @($plan.ProcTemp))) {
    if ($seen.ContainsKey($p.Id)) { continue }
    $seen[$p.Id] = $true
    try {
      Stop-Process -Id $p.Id -Force -ErrorAction Stop
      $killed++
    } catch { }
  }
  if ($killed -gt 0) { Write-Host ("  [结束] {0} 个后台进程" -f $killed) -ForegroundColor Gray }
  $nPerm += $killed

  Save-State $s
  Write-Host ''
  if ($m -eq 'Game') {
    Write-Host ("游戏模式完成：临时关闭 {0} 项 + 结束 {1} 个后台进程，下次登录后自动恢复。" -f $tempCount, $killed) -ForegroundColor Cyan
    Write-Log ("游戏模式完成：临时 {0} 项，结束进程 {1} 个（下次登录自动恢复）" -f $tempCount, $killed)
  } else {
    Write-Host ("清理完成：永久关闭 {0} 项；临时关闭手机互联 {1} 项（重启登录后自动恢复）。" -f $nPerm, $tempCount) -ForegroundColor Cyan
    Write-Log ("清理完成：永久 {0} 项，临时(手机互联) {1} 项" -f $nPerm, $tempCount)
  }
  try {
    $permSvc = @($plan.SvcPermanent | ForEach-Object { $_.Name }) -join ', '
    $permTask = @($plan.TaskPermanent | ForEach-Object { $_.TaskName }) -join ', '
    $permRun = @($plan.RunPermanent | ForEach-Object { $_.Hive + '\' + $_.Name }) -join ', '
    $permProc = @($plan.ProcPermanent | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', '
    Write-Log ("  永久停用服务：[{0}] 任务：[{1}] 自启：[{2}] 进程：[{3}]" -f $permSvc, $permTask, $permRun, $permProc)
  } catch { }
}

# ================= 登录时自动恢复手机驱动 =================
function Invoke-Restore {
  $s = Load-State
  $total = $s.Services.Count + $s.Tasks.Count + $s.RunEntries.Count + $s.AppStartup.Count
  if ($total -eq 0) { Unregister-AutoRestore; return }

  $skipCount = 0
  foreach ($e in $s.RunEntries) {
    if (Test-AlwaysRemove @($e.Name, $e.Value)) { $skipCount++; continue }
    $rk = Open-RunKey $e.Hive $true
    if (-not $rk) { continue }
    try {
      $rk.SetValue($e.Name, $e.Value, [Microsoft.Win32.RegistryValueKind]$e.Kind)
    } catch { }
    $rk.Close()
  }
  foreach ($a in $s.AppStartup) {
    if (Test-AlwaysRemove @($a.Name)) { $skipCount++; continue }
    if (Test-Path -LiteralPath $a.Path) {
      try { Set-ItemProperty -LiteralPath $a.Path -Name State -Value ([int]$a.State) } catch { }
    }
  }
  foreach ($t in $s.Tasks) {
    if (Test-AlwaysRemove @([string]$t.TaskName)) { $skipCount++; continue }
    try { Enable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null } catch { }
  }
  foreach ($sv in $s.Services) {
    if (Test-AlwaysRemove @([string]$sv.Name)) { $skipCount++; continue }
    $startArg = 'demand'
    if ($sv.StartMode -eq 'Auto') { $startArg = 'auto' } elseif ($sv.StartMode -eq 'Disabled') { $startArg = 'disabled' }
    & sc.exe config $sv.Name start= $startArg | Out-Null
    if ($sv.WasRunning) { Start-ServiceSafe $sv.Name }
  }

  Save-State (New-State)
  Unregister-AutoRestore
  Write-Log ("登录自动恢复：服务 {0} 个、自启项 {1} 个、计划任务 {2} 个、应用启动 {3} 个；永久清理项跳过 {4} 个" -f $s.Services.Count, $s.RunEntries.Count, $s.Tasks.Count, $s.AppStartup.Count, $skipCount)
}

# ================= 入口 =================
if ($Restore) {
  Invoke-Restore
  return
}

Invoke-Clean
if (-not $DryRun) {
  Write-Host ''
  [void](Read-Host '按回车键关闭窗口')
}
