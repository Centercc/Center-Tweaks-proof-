<# :
@echo off
set "SELF=%~f0"
start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -Command "iex (Get-Content -LiteralPath $env:SELF -Raw)"
exit /b
#>
$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if ($PSCommandPath -and -not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
try {
$self = ([string]$env:SELF).Replace("'","''"); $path = $PSCommandPath.Replace("'","''")
Start-Process powershell -Verb RunAs -WindowStyle Hidden -Wait -ErrorAction Stop -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -Command `"`$env:SELF='$self'; & '$path'`""
exit
} catch {}
}
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
try {
Add-Type -Namespace Shell -Name Api -MemberDefinition '[DllImport("shell32.dll", CharSet=CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
[void][Shell.Api]::SetCurrentProcessExplicitAppUserModelID('CenterTweaks.App')
} catch {}
function Run-Hidden($exe,$line) {
$i = New-Object Diagnostics.ProcessStartInfo($exe,$line)
$i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
$p = [Diagnostics.Process]::Start($i); $o = $p.StandardOutput.ReadToEnd(); $p.WaitForExit()
$o -split "`r?`n"
}
function powercfg { Run-Hidden 'powercfg.exe' ($args -join ' ') }
$dir    = Join-Path $env:LOCALAPPDATA 'FortniteBoost'
$backup = Join-Path $dir 'backup.json'
$ini    = Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini'
$iniBak = Join-Path $dir 'GameUserSettings.ini.bak'
New-Item -ItemType Directory -Force $dir | Out-Null
$appVersion = [int]('CTVER:11'.Substring(6))
$publicKey = '<RSAKeyValue><Modulus>iaJ5zsp72Id/fFZMnGcTqD3qmRjVDyTsq2GRn+H+pNMGFa2WXESqDpY7uEJJCDGkcwCWc/6pEJOkAE2T2HVfalRZP9IQwy2bOok9PKRZtGUMSUAOZQhLVgllYGu3RW1vjZ73N+nEuKI1JdkgZrIcqu8UC6WuIS8TO1sLxk9vyhyOdGNoZw+verfJU7rDOogD1Pk/HmF5ws7dYSgiggEg0CEoGNTghWlVwT9BbqEbO1xygnOQHNs1AA0Z3xc00B0c1xhZOiG1mRVZkAHZXzMgTBwhm2nJdS1Jc6QYFYPJYdi4Li0ah9nAk92GpBfox3+PjObY+p/lsMtVJhDdNHqSMw==</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
function Read-Signed($text) {
try {
$parts = $text.Trim().Split('.')
$data = [Convert]::FromBase64String($parts[0])
$rsa = New-Object Security.Cryptography.RSACryptoServiceProvider
$rsa.PersistKeyInCsp = $false
$rsa.FromXmlString($publicKey)
if ($rsa.VerifyData($data, 'SHA256', [Convert]::FromBase64String($parts[1]))) { [Text.Encoding]::UTF8.GetString($data) }
} catch {}
}
function Get-UpdateUrl($exe) {
$text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($exe))
$i = $text.LastIndexOf(('CT' + 'URL:'), [StringComparison]::Ordinal)
if ($i -lt 0) { return }
$url = Read-Signed $text.Substring($i + 6)
if ($url -like 'URL:https://*/banned.txt') { $url.Substring(4) -replace 'banned\.txt$', 'update.txt' }
}
function Read-Update($signed) {
$m = Read-Signed $signed
if (-not $m -or $m -notmatch '^UPD:(\d+)\|([0-9a-f]{64})\|(https://\S+)$') { return }
if ([int]$matches[1] -le $appVersion) { return }
@{Version=[int]$matches[1]; Hash=$matches[2]; Url=$matches[3]}
}
function Find-Update {
try {
$url = Get-UpdateUrl $env:SELF
if (-not $url) { return }
[Net.ServicePointManager]::SecurityProtocol = 3072
$req = [Net.WebRequest]::Create($url + '?t=' + [DateTime]::UtcNow.Ticks)
$req.Timeout = 8000
$res = $req.GetResponse()
try { Read-Update ((New-Object IO.StreamReader($res.GetResponseStream())).ReadToEnd()) } finally { $res.Close() }
} catch {}
}
function Save-Update($u, $path) {
[Net.ServicePointManager]::SecurityProtocol = 3072
$wc = New-Object Net.WebClient
$wc.Headers['User-Agent'] = 'CenterTweaks'
$task = $wc.DownloadFileTaskAsync([Uri]$u.Url, $path)
while (-not $task.IsCompleted) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
$wc.Dispose()
if ($task.IsFaulted) { throw 'download failed' }
$sha = [Security.Cryptography.SHA256]::Create()
$hash = -join ($sha.ComputeHash([IO.File]::ReadAllBytes($path)) | ForEach-Object { $_.ToString('x2') })
if ($hash -ne $u.Hash) { Remove-Item -LiteralPath $path -Force; throw 'the file did not match' }
}
function Switch-Exe($self, $new) {
$old = "$self.old"
Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
Move-Item -LiteralPath $self -Destination $old -ErrorAction Stop
try { Move-Item -LiteralPath $new -Destination $self -ErrorAction Stop }
catch { Move-Item -LiteralPath $old -Destination $self; throw }
}
function Show-Update($u) {
$f = New-Object Windows.Forms.Form
$f.Text = 'Center Tweaks'; $f.ClientSize = New-Object Drawing.Size(420,200)
$f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
$f.StartPosition = 'CenterScreen'; $f.TopMost = $true
$f.BackColor = [Drawing.Color]::FromArgb(13,9,16); $f.ForeColor = [Drawing.Color]::White
$title = New-Object Windows.Forms.Label; $title.SetBounds(20,20,380,36); $title.TextAlign = 'MiddleCenter'
$title.Text = 'UPDATE REQUIRED'; $title.Font = New-Object Drawing.Font('Segoe UI',18,[Drawing.FontStyle]::Bold)
$info = New-Object Windows.Forms.Label; $info.SetBounds(20,66,380,48); $info.TextAlign = 'MiddleCenter'
$info.Text = 'A new version of Center Tweaks is available.'; $info.Font = New-Object Drawing.Font('Segoe UI',10)
$go = New-Object Windows.Forms.Button; $go.SetBounds(110,130,200,42); $go.Text = 'UPDATE NOW'
$go.FlatStyle = 'Flat'; $go.FlatAppearance.BorderSize = 0; $go.Cursor = 'Hand'
$go.BackColor = [Drawing.Color]::FromArgb(139,41,219); $go.Font = New-Object Drawing.Font('Segoe UI',11,[Drawing.FontStyle]::Bold)
$f.Controls.AddRange(@($title,$info,$go))
$go.Add_Click({
$go.Enabled = $false; $info.Text = 'Downloading...'
try {
$new = "$env:SELF.new"
try { [IO.File]::WriteAllBytes($new, [byte[]]@()) }
catch { $new = Join-Path $env:USERPROFILE "Downloads\CenterTweaks-v$($u.Version).exe" }
Save-Update $u $new
if ($new -eq "$env:SELF.new") { Switch-Exe $env:SELF $new; Start-Process -FilePath $env:SELF }
else { Start-Process explorer.exe "/select,`"$new`"" }
$f.Close()
} catch { $info.Text = "Update failed: $($_.Exception.Message). Try again."; $go.Enabled = $true }
})
[void]$f.ShowDialog()
}
Remove-Item -LiteralPath "$env:SELF.old" -Force -ErrorAction SilentlyContinue
$setFile = Join-Path $env:LOCALAPPDATA 'FortniteBoost\settings.json'
$cfg = @{lang='en'; updates=$true; intro=$true; glass=$true}
try { (Get-Content $setFile -Raw -ErrorAction Stop | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $cfg[$_.Name] = $_.Value } } catch {}
$words = @{'Home'='Hem|Start|Accueil';'Optimize'='Optimera|Optimieren|Optimiser';'Network'='N\u00e4tverk|Netzwerk|R\u00e9seau';'Internet'='Internet|Internet|Internet';'Mouse'='Mus|Maus|Souris';'Tools'='Verktyg|Tools|Outils';'Debloat'='Rensa|Aufr\u00e4umen|Nettoyer';'Settings'='Inst\u00e4llningar|Einstellungen|Param\u00e8tres';'QUICK ACTIONS'='SNABBVAL|SCHNELLZUGRIFF|ACTIONS RAPIDES';'Restore Point'='\u00c5terst\u00e4llningspunkt|Sicherungspunkt|Point de restauration';'CPU Usage by App'='CPU per app|CPU pro App|CPU par appli';'Background Apps'='Bakgrundsappar|Hintergrund-Apps|Applis en arri\u00e8re-plan';'RAM Cleaner'='Rensa RAM|RAM leeren|Nettoyer la RAM';'Speed Checklist'='Checklista|Checkliste|Liste de contr\u00f4le';'Undo My Changes'='\u00c5ngra \u00e4ndringar|R\u00fcckg\u00e4ngig machen|Annuler les changements';'GPU HISTORY'='GPU-HISTORIK|GPU-VERLAUF|HISTORIQUE GPU';'Tweaks'='Justeringar|Optimierungen|R\u00e9glages syst\u00e8me';'Apply recommended'='Anv\u00e4nd f\u00f6rslagen|Empfohlene anwenden|Appliquer conseill\u00e9s';'Undo all'='\u00c5ngra alla|Alles r\u00fcckg\u00e4ngig|Tout annuler';'Search:'='S\u00f6k:|Suche:|Chercher :';'Language'='Spr\u00e5k|Sprache|Langue';'Check for updates at startup'='S\u00f6k uppdateringar vid start|Beim Start nach Updates suchen|Chercher les mises \u00e0 jour au d\u00e9marrage';'Intro animation'='Introanimation|Intro-Animation|Animation d''intro';'See-through window'='Genomskinligt f\u00f6nster|Transparentes Fenster|Fen\u00eatre transparente';'Open backup folder'='\u00d6ppna s\u00e4kerhetskopior|Backup-Ordner \u00f6ffnen|Ouvrir les sauvegardes';'ON'='P\u00c5|AN|ACTIV\u00c9';'OFF'='AV|AUS|D\u00c9SACTIV\u00c9'}
function T($k) {
$i = [array]::IndexOf(@('sv','de','fr'),[string]$cfg.lang)
if ($i -lt 0 -or -not $words.ContainsKey($k)) { return $k }
[regex]::Unescape($words[$k].Split('|')[$i])
}
$update = if ($cfg.updates) { Find-Update }
if ($update) { Show-Update $update; [Environment]::Exit(0) }
$tweaks = @(
@{Path='HKCU:\Software\Microsoft\GameBar'; Name='AutoGameModeEnabled'; Value=1},
@{Path='HKCU:\System\GameConfigStore'; Name='GameDVR_Enabled'; Value=0},
@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled'; Value=0}
)
function Log($m,$c) {
if (-not $c) {
$c = if ($m -match 'Could not|not applied|Not applied|declined|was not') { 'Orange' }
elseif ($m -match 'freed|restored|created|Applied|disabled|changed to| on\b|^Closed') { 'LightGreen' }
elseif ($m -match '^BIGGEST|^Welcome|^Fastest') { 'DeepSkyBlue' } else { 'Gainsboro' }
}
$out.SelectionStart = $out.TextLength; $out.SelectionColor = [Drawing.Color]::FromName($c)
$out.AppendText("$m`n"); $out.ScrollToCaret()
}
function Ask($m) { [Windows.Forms.MessageBox]::Show($m,'Center Tweaks','YesNo','Question') -eq 'Yes' }
function New-RestorePoint {
if (-not (Ask "Create a restore point?`nThis also turns on System Protection for your Windows drive if it is off. Windows will ask for admin permission.")) { return }
$rp = Join-Path $dir 'restorepoint.ps1'
@'
try {
Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
Checkpoint-Computer -Description 'Center Tweaks' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningVariable w
if ($w) { exit 2 } else { exit 0 }
} catch { exit 1 }
'@ | Set-Content $rp
Log 'Creating restore point, this can take a minute...'
$form.Refresh()
try {
$p = Start-Process powershell -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$rp`""
switch ($p.ExitCode) {
0 { Log 'Restore point created.' }
2 { Log 'No new point made: Windows allows one per 24 hours by default.' }
default { Log 'Could not create a restore point.' }
}
} catch { Log 'Admin permission was declined. No restore point made.' }
}
function Run-Admin($code) {
$f = Join-Path $dir 'admin.ps1'
$code.Replace('__DIR__', $dir.Replace("'","''")) | Set-Content $f
$form.Refresh()
try { (Start-Process powershell -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$f`"").ExitCode }
catch { Log 'Admin permission was declined.'; -1 }
}
function Set-CpuPlan {
$file = Join-Path $dir 'newplan.txt'
$g = if (Test-Path $file) { (Get-Content $file).Trim() }
if (-not $g -or -not ((powercfg /list) -match $g)) {
$g = [regex]::Match([string](powercfg /duplicatescheme SCHEME_MIN), '[0-9a-f-]{36}').Value
if (-not $g) { Log 'Could not create the power plan.'; return }
$g | Set-Content $file
powercfg /changename $g 'Center Tweaks'
}
powercfg -setacvalueindex $g SUB_SLEEP AWAYMODE 0
powercfg -setacvalueindex $g SUB_SLEEP ALLOWSTANDBY 0
powercfg -setacvalueindex $g SUB_SLEEP HYBRIDSLEEP 0
powercfg -setacvalueindex $g SUB_PROCESSOR PROCTHROTTLEMIN 100
powercfg /setactive $g
if ((Get-Plan) -eq $g) { Log 'CPU power plan on (minimum CPU state 100%, sleep off).' } else { Log 'Could not switch power plan.' }
}
function Set-Kernel {
if (-not (Ask "Also apply 'Disable Kernel Memory Mitigations'?`nIt edits Windows boot settings, has no proven FPS gain, and can trigger a BitLocker recovery prompt. Have your recovery key ready. Recommended: No.")) { return }
$code = Run-Admin @'
$f = '__DIR__\bcd.txt'
if (-not (Test-Path $f)) {
$l = bcdedit /enum '{current}' | Select-String '^allowedinmemorysettings'
$old = if ($l) { ($l.Line -split '\s+')[-1] } else { 'none' }
Set-Content $f $old
}
bcdedit /set '{current}' allowedinmemorysettings 0x0
exit $LASTEXITCODE
'@
if ($code -eq 0) { Log 'Kernel memory setting applied. Restart your PC.' } else { Log 'Kernel memory setting was not applied.' }
}
function Set-Network {
if (-not (Ask "Disable NetBIOS over TCP/IP?`nOld network shares, printers or NAS drives may stop showing up.")) { return }
$code = Run-Admin @'
$ErrorActionPreference = 'Stop'
try {
$keys = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces'
$f = '__DIR__\netbios.json'
if (-not (Test-Path $f)) {
@($keys | ForEach-Object { @{Key=$_.PSPath; Value=(Get-ItemProperty $_.PSPath).NetbiosOptions} }) | ConvertTo-Json | Set-Content $f
}
$keys | ForEach-Object { Set-ItemProperty $_.PSPath -Name NetbiosOptions -Value 2 -Type DWord }
exit 0
} catch { exit 1 }
'@
if ($code -eq 0) { Log 'NetBIOS over TCP/IP disabled. Restart your PC.' } else { Log 'NetBIOS was not changed.' }
}
function Find-Dns {
$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
if (-not $route) { Log 'No internet connection found.'; return }
$ad = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex
$current = (Get-DnsClientServerAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4).ServerAddresses | Select-Object -First 1
$list = [ordered]@{ 'Cloudflare'=@('1.1.1.1','1.0.0.1'); 'Google'=@('8.8.8.8','8.8.4.4'); 'Quad9'=@('9.9.9.9','149.112.112.112'); 'OpenDNS'=@('208.67.222.222','208.67.220.220') }
if ($current) { $list['Your current'] = @($current) }
Log 'Testing DNS servers, please wait...'; $form.Refresh()
$results = foreach ($name in $list.Keys) {
$times = @()
foreach ($round in 1..3) {
foreach ($site in 'epicgames.com','fortnite.com','google.com','youtube.com') {
try {
$sw = [Diagnostics.Stopwatch]::StartNew()
Resolve-DnsName $site -Type A -Server $list[$name][0] -DnsOnly -QuickTimeout -ErrorAction Stop | Out-Null
$times += $sw.Elapsed.TotalMilliseconds
} catch {}
}
[Windows.Forms.Application]::DoEvents()
}
if ($times.Count -ge 10) {
$sorted = @($times | Sort-Object)
$ms = [math]::Round($sorted[[int][math]::Floor($sorted.Count/2)],1)
Log ('{0,-14}{1,8} ms' -f $name,$ms)
[pscustomobject]@{Name=$name; Ms=$ms; Ips=$list[$name]}
} else { Log "$name did not respond reliably." }
}
$best = $results | Sort-Object Ms | Select-Object -First 1
if (-not $best) { Log 'No DNS server could be tested.'; return }
Log "Fastest: $($best.Name)"
if ($best.Name -eq 'Your current') { Log 'You already have the fastest one. Nothing changed.'; return }
if (-not (Ask "Use $($best.Name) DNS ($($best.Ips -join ', ')) on '$($ad.Name)'?")) { return }
$ips = ($best.Ips | ForEach-Object { "'$_'" }) -join ','
$code = Run-Admin (@'
$ErrorActionPreference = 'Stop'
try {
$f = '__DIR__\dns.json'
if (-not (Test-Path $f)) {
$old = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\__GUID__').NameServer
@{Guid='__GUID__'; Old=[string]$old} | ConvertTo-Json | Set-Content $f
}
Get-NetAdapter | Where-Object { $_.InterfaceGuid -eq '__GUID__' } | Set-DnsClientServerAddress -ServerAddresses __IPS__
Clear-DnsClientCache
exit 0
} catch { exit 1 }
'@).Replace('__GUID__', $ad.InterfaceGuid).Replace('__IPS__', $ips)
if ($code -eq 0) { Log "DNS changed to $($best.Name)." } else { Log 'DNS was not changed.' }
}
function Show-Menu($title, $labels) {
$w = New-Object Windows.Forms.Form
$w.Text = $title; $w.ClientSize = New-Object Drawing.Size(320,(26 + 62 * $labels.Count))
$w.BackColor = RGB 9 5 12; $w.ForeColor = [Drawing.Color]::White
$w.FormBorderStyle = 'FixedDialog'; $w.MaximizeBox = $false; $w.MinimizeBox = $false
$w.StartPosition = 'CenterParent'
$y = 18; $answers = 'Yes','No','Retry','Ignore'
foreach ($n in 0..($labels.Count - 1)) {
$b = New-Object Windows.Forms.Button
$b.SetBounds(32,$y,256,48); $b.Text = $labels[$n]; $b.DialogResult = $answers[$n]
$b.FlatStyle = 'Flat'; $b.Font = Font 'Segoe UI' 11 'Bold'; $b.BackColor = RGB 24 14 32
$b.FlatAppearance.BorderColor = RGB 139 41 219
$w.Controls.Add($b); $y += 62
}
[string]$w.ShowDialog($form)
$w.Dispose()
}
function Show-Network {
switch (Show-Menu 'Network' 'Find Best DNS Server','Disable NetBIOS') {
'Yes' { Find-Dns }
'No' { Set-Network }
}
}
function Start-Blocker {
$exe = Join-Path $dir 'Wub.exe'
if (-not (Test-Path $exe) -and $env:SELF) { $exe = Join-Path (Split-Path $env:SELF) 'Windows_Update_Blocker_1_8.exe' }
if (-not (Test-Path $exe)) { Log 'Put Windows_Update_Blocker_1_8.exe in the same folder as this file.'; return }
if ((Get-FileHash $exe -Algorithm SHA256).Hash -ne 'AAC1123F17F8569A36BF93876CEA30E15103FD2379B401A79129A2A6E7285AC2') { Log 'Blocker file does not match the expected copy. Not running it.'; return }
if (-not (Ask "WHY RUN IT: it stops Windows Update from downloading in the background or restarting your PC while you play. It does not raise FPS.`n`nRISK: while blocked you get no security fixes, and games or drivers may need updates. Turn updates back on at least once a week, using Enable Updates in the blocker. 'Undo My Changes' does not do this.`n`nOpen it?")) { return }
try { Start-Process $exe -Verb RunAs; Log 'Windows Update Blocker opened.' } catch { Log 'Admin permission was declined.' }
}
function Disable-Services {
if (-not (Ask "Disable Windows Search indexing and SysMain?`nFile and Start menu searches may get slower, and some apps may open more slowly. FPS gain is usually small or none.")) { return }
$code = Run-Admin @'
$ErrorActionPreference = 'Stop'
try {
$root = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$f = '__DIR__\services.json'
if (-not (Test-Path $f)) {
@('WSearch','SysMain' | ForEach-Object {
$r = Get-ItemProperty "$root\$_"
@{Name=$_; Start=$r.Start; Delayed=[int]$r.DelayedAutostart}
}) | ConvertTo-Json | Set-Content $f
}
foreach ($n in 'WSearch','SysMain') {
Set-Service $n -StartupType Disabled
Stop-Service $n -Force
}
exit 0
} catch { exit 1 }
'@
if ($code -eq 0) { Log 'Search indexing and SysMain disabled.' } else { Log 'Could not fully disable the services. Use Undo My Changes to restore them.' }
}
function Open-WriteCache {
Start-Process devmgmt.msc
Log 'Device Manager opened. Open "Disk drives", double-click your drive, go to the Policies tab,'
Log 'tick "Enable write caching on the device", then OK. If it is already ticked, you are done.'
Log 'Leave "Turn off Windows write-cache buffer flushing" UNTICKED (risk of data loss).'
}
function Undo-Admin($only='*') {
if (-not (Get-ChildItem $dir | Where-Object { $_.Name -like $only -and $_.Name -match '^(bcd\.txt|netbios\.json|dns\.json|services\.json)$' })) { return }
$code = Run-Admin (@'
$bad = 0
$f = '__DIR__\services.json'
if ((Test-Path $f) -and ($f -like '*__ONLY__')) {
try {
foreach ($r in (Get-Content $f -Raw | ConvertFrom-Json)) {
$k = "HKLM:\SYSTEM\CurrentControlSet\Services\$($r.Name)"
$mode = switch ($r.Start) { 2 {'Automatic'} 3 {'Manual'} default {'Disabled'} }
Set-Service $r.Name -StartupType $mode -ErrorAction Stop
Set-ItemProperty $k -Name DelayedAutostart -Value $r.Delayed -Type DWord -ErrorAction Stop
if ($r.Start -eq 2) { Start-Service $r.Name -ErrorAction Stop }
}
Remove-Item $f
} catch { $bad = 1 }
}
$f = '__DIR__\dns.json'
if ((Test-Path $f) -and ($f -like '*__ONLY__')) {
try {
$d = Get-Content $f -Raw | ConvertFrom-Json
$a = Get-NetAdapter | Where-Object { $_.InterfaceGuid -eq $d.Guid }
if (-not $a) { throw 'adapter missing' }
if ($d.Old) { $a | Set-DnsClientServerAddress -ServerAddresses ($d.Old -split '[, ]+') -ErrorAction Stop }
else { $a | Set-DnsClientServerAddress -ResetServerAddresses -ErrorAction Stop }
Remove-Item $f
} catch { $bad = 1 }
}
$f = '__DIR__\netbios.json'
if ((Test-Path $f) -and ($f -like '*__ONLY__')) {
foreach ($r in (Get-Content $f -Raw | ConvertFrom-Json)) {
if ($null -eq $r.Value) { Remove-ItemProperty $r.Key -Name NetbiosOptions -ErrorAction SilentlyContinue }
else { Set-ItemProperty $r.Key -Name NetbiosOptions -Value $r.Value -Type DWord -ErrorAction SilentlyContinue }
}
Remove-Item $f
}
$f = '__DIR__\bcd.txt'
if ((Test-Path $f) -and ($f -like '*__ONLY__')) {
$old = (Get-Content $f).Trim()
if ($old -eq 'none') { bcdedit /deletevalue '{current}' allowedinmemorysettings }
else { bcdedit /set '{current}' allowedinmemorysettings $old }
if ($LASTEXITCODE -eq 0) { Remove-Item $f } else { $bad = 1 }
}
exit $bad
'@).Replace('__ONLY__',$only)
if ($code -eq 0) { Log 'Settings restored. Restart your PC.' } else { Log 'Some admin settings were not restored.' }
}
function Has($n) { Test-Path (Join-Path $dir $n) }
function Undo-Game {
if (-not (Test-Path $backup)) { return }
foreach ($r in (Get-Content $backup -Raw | ConvertFrom-Json).Reg) {
if ($null -eq $r.Value) { Remove-ItemProperty $r.Path -Name $r.Name -ErrorAction SilentlyContinue }
else { Set-ItemProperty $r.Path -Name $r.Name -Value $r.Value -Type DWord }
}
Remove-Item $backup
Log 'Game Mode and recording settings restored.'
}
function Undo-Cpu {
$np = Join-Path $dir 'newplan.txt'; $op = Join-Path $dir 'oldplan.txt'
if (-not (Test-Path $np)) { return }
$old = if (Test-Path $op) { (Get-Content $op).Trim() } elseif (Test-Path $backup) { (Get-Content $backup -Raw | ConvertFrom-Json).Plan }
if (-not $old) { $old = 'SCHEME_BALANCED' }
powercfg /setactive $old
powercfg /delete (Get-Content $np).Trim()
Remove-Item $np; if (Test-Path $op) { Remove-Item $op }
Log 'Previous power plan restored.'
}
function Toggle-Game {
if (Test-Path $backup) { Undo-Game; return }
$old = foreach ($t in $tweaks) {
@{Path=$t.Path; Name=$t.Name; Value=(Get-ItemProperty $t.Path -Name $t.Name -ErrorAction SilentlyContinue).($t.Name)}
}
@{Reg=@($old)} | ConvertTo-Json -Depth 4 | Set-Content $backup
foreach ($t in $tweaks) {
if (-not (Test-Path $t.Path)) { New-Item $t.Path -Force | Out-Null }
Set-ItemProperty $t.Path -Name $t.Name -Value $t.Value -Type DWord
}
Log 'Game Mode on, background recording off.'
}
function Toggle-Cpu {
if (Has 'newplan.txt') { Undo-Cpu; return }
if (Has 'ultimate.txt') { Log 'Turn off "Ultimate Performance" first.'; return }
if (Has 'coreplan.txt') { Log 'Press "Undo My Changes" first.'; return }
[regex]::Match([string](powercfg /getactivescheme), '[0-9a-f-]{36}').Value | Set-Content (Join-Path $dir 'oldplan.txt')
Set-CpuPlan
}
function Set-Mouse {
Start-Process control.exe -ArgumentList 'main.cpl,,2'
Log 'Mouse settings opened. On the Pointer Options tab, UNTICK "Enhance pointer precision", then click OK.'
}
function Show-Hogs {
Log 'Measuring for 3 seconds...'; $form.Refresh()
$before = @{}
Get-Process | ForEach-Object { $before[$_.Id] = $_.CPU }
$sw = [Diagnostics.Stopwatch]::StartNew()
Start-Sleep 3
$now = Get-Process
$secs = $sw.Elapsed.TotalSeconds
$rows = $now | Where-Object { $_.Id -ne 0 -and $before.ContainsKey($_.Id) } |
Group-Object ProcessName | ForEach-Object {
$used = 0; $ram = 0
foreach ($p in $_.Group) { $used += $p.CPU - $before[$p.Id]; $ram += $p.WorkingSet64 }
[pscustomobject]@{ App=$_.Name; CPU=[math]::Round(100*$used/$secs/[Environment]::ProcessorCount,1); RAM=[math]::Round($ram/1MB) }
} | Sort-Object CPU,RAM -Descending | Select-Object -First 12
Log 'TOP APPS                     CPU      RAM' 'DeepSkyBlue'
$max = [math]::Max(1,($rows | Measure-Object CPU -Maximum).Maximum)
foreach ($r in $rows) {
$n = if ($r.App.Length -gt 17) { $r.App.Substring(0,17) } else { $r.App }
$fill = [int][math]::Round(10 * $r.CPU / $max)
$bar = ([string][char]0x2588) * $fill + ([string][char]0x2591) * (10 - $fill)
$col = if ($r.CPU -ge 10) { 'Orange' } elseif ($r.CPU -ge 1) { 'DeepSkyBlue' } else { 'Thistle' }
Log ('{0,-17} {1} {2,5}% {3,6}MB' -f $n,$bar,$r.CPU,$r.RAM) $col
}
}
function Close-Background {
$known = 'brave','chrome','msedge','firefox','opera','Discord','Spotify','steam','obs64','OneDrive','ms-teams','wallpaper32','wallpaper64','EADesktop','Battle.net'
$found = 0
foreach ($name in $known) {
$p = Get-Process -Name $name -ErrorAction SilentlyContinue
if (-not $p) { continue }
$found++
$mb = [math]::Round(($p | Measure-Object WorkingSet64 -Sum).Sum / 1MB)
Log "Running in background: $name ($mb MB)"
if (Ask "Close $name ($mb MB)? Save your work first. Keep Discord or OBS if you're using them.") {
$p | Stop-Process -Force -ErrorAction SilentlyContinue
Log "Closed $name."
}
}
if (-not $found) { Log 'No common background apps running.' }
}
function Show-Checklist {
Log "BIGGEST GAINS (do these once)"
Log "1. Fortnite > Video > Rendering Mode: Performance"
Log "2. Fortnite > Video > NVIDIA Reflex: On + Boost"
Log "3. Windows display settings: highest monitor Hz"
Log "4. NVIDIA Control Panel: Prefer maximum performance"
Log "5. BIOS: turn on XMP"
}
$mm = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$ctl = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control'
function V($p,$n,$v,$k='DWord') { @{P=$p; N=$n; V=$v; K=$k} }
function Get-Spec($id) {
switch ($id) {
'delivery' { V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0 }
'svchost' { V $ctl 'SvcHostSplitThresholdInKB' ([int][math]::Min([int]::MaxValue, (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1KB)) }
'cloudsync' {
V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\SettingSync' 'DisableSettingSync' 2
V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\SettingSync' 'DisableSettingSyncUserOverride' 1
}
'gamepriority' { V "$mm\Tasks\Games" 'GPU Priority' 8; V "$mm\Tasks\Games" 'Priority' 6; V "$mm\Tasks\Games" 'Scheduling Category' 'High' 'String'; V "$mm\Tasks\Games" 'SFIO Priority' 'High' 'String' }
'powerthrottle' { V "$ctl\Power\PowerThrottling" 'PowerThrottlingOff' 1 }
'hags' { V "$ctl\GraphicsDrivers" 'HwSchMode' 2 }
'mpo' { V 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode' 5 }
'epic' { foreach ($n in 'EpicGamesLauncher.exe','EpicWebHelper.exe') { V "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$n\PerfOptions" 'CpuPriorityClass' 5 } }
'windowed' {
$k = 'HKEY_CURRENT_USER\Software\Microsoft\DirectX\UserGpuPreferences'
$old = [string][Microsoft.Win32.Registry]::GetValue($k,'DirectXUserGlobalSettings','')
V $k 'DirectXUserGlobalSettings' (($old -replace 'SwapEffectUpgradeEnable=\d;','') + 'SwapEffectUpgradeEnable=1;') 'String'
}
'games' { V $mm 'SystemResponsiveness' 10 }
'priority' { V "$ctl\PriorityControl" 'Win32PrioritySeparation' 38 }
'ntfs' { V "$ctl\FileSystem" 'NtfsDisableLastAccessUpdate' -2147483647 }
'keyboard' { V 'HKEY_CURRENT_USER\Control Panel\Keyboard' 'KeyboardDelay' '0' 'String'; V 'HKEY_CURRENT_USER\Control Panel\Keyboard' 'KeyboardSpeed' '31' 'String' }
'mouse' { foreach ($n in 'MouseSpeed','MouseThreshold1','MouseThreshold2') { V 'HKEY_CURRENT_USER\Control Panel\Mouse' $n '0' 'String' } }
'throttle' { V $mm 'NetworkThrottlingIndex' -1 }
'nagle' {
Get-ChildItem 'Registry::HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces' -ErrorAction SilentlyContinue |
Where-Object { $_.GetValue('DhcpIPAddress') -or $_.GetValue('IPAddress') } |
ForEach-Object { V $_.Name 'TcpAckFrequency' 1; V $_.Name 'TCPNoDelay' 1 }
}
'llmnr' { V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' 'EnableMulticast' 0 }
'startup' { V 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize' 'StartupDelayInMSec' 0 }
'bgapps' { V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsRunInBackground' 2 }
'shutdown' { V 'HKEY_CURRENT_USER\Control Panel\Desktop' 'WaitToKillAppTimeout' '2000' 'String'; V 'HKEY_CURRENT_USER\Control Panel\Desktop' 'HungAppTimeout' '2000' 'String' }
'edge' { foreach ($n in 'StartupBoostEnabled','BackgroundModeEnabled') { V 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Edge' $n 0 } }
'transparency' { V 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0 }
'nic' {
Get-ChildItem "Registry::$ctl\Class\{4d36e972-e325-11ce-bfc1-08002be10318}" -ErrorAction SilentlyContinue |
Where-Object { $null -ne $_.GetValue('*EEE') } | ForEach-Object { V $_.Name '*EEE' '0' 'String' }
}
}
}
$userTweaks = 'keyboard','mouse','startup','shutdown','transparency','windowed'
function Run-Reg($code,$admin) {
if ($admin) { return (Run-Admin ($code + "`nexit `$bad")) }
Invoke-Expression $code; $bad
}
function Undo-Reg($ids) {
$files = @($ids | Where-Object { Has "tw_$_.json" } | ForEach-Object { Join-Path $dir "tw_$_.json" })
if (-not $files) { return }
$list = ($files | ForEach-Object { "'" + $_.Replace("'","''") + "'" }) -join ','
$code = @'
$bad = 0
foreach ($f in @(__FILES__)) {
try {
foreach ($r in (Get-Content $f -Raw | ConvertFrom-Json)) {
if ($null -eq $r.Old) { Remove-ItemProperty "Registry::$($r.P)" -Name $r.N -ErrorAction SilentlyContinue }
else { [Microsoft.Win32.Registry]::SetValue($r.P, $r.N, $r.Old, [Microsoft.Win32.RegistryValueKind]$r.K) }
}
Remove-Item $f
} catch { $bad = 1 }
}
'@.Replace('__FILES__',$list)
$admin = [bool]($ids | Where-Object { $_ -notin $userTweaks })
if ((Run-Reg $code $admin) -eq 0) { Log 'Setting restored. Restart to finish.' } else { Log 'Could not restore everything.' }
}
function Tweak($id) {
if (Has "tw_$id.json") { Undo-Reg @($id); return }
$spec = @(Get-Spec $id)
if (-not $spec) { Log 'Your hardware does not offer this setting.'; return }
foreach ($x in $spec) { $x.Old = [Microsoft.Win32.Registry]::GetValue($x.P, $x.N, $null) }
$json = (ConvertTo-Json $spec).Replace("'","''")
$file = (Join-Path $dir "tw_$id.json").Replace("'","''")
$code = @'
$bad = 0
try {
$json = '__JSON__'
Set-Content '__FILE__' $json
foreach ($r in (ConvertFrom-Json $json)) { [Microsoft.Win32.Registry]::SetValue($r.P, $r.N, $r.V, [Microsoft.Win32.RegistryValueKind]$r.K) }
} catch { $bad = 1; Set-Content '__DIR__\error.txt' $_ }
'@.Replace('__DIR__',$dir.Replace("'","''")).Replace('__JSON__',$json).Replace('__FILE__',$file)
if ((Run-Reg $code ($id -notin $userTweaks)) -ne 0) {
Log 'Not applied.'
$why = Get-Content (Join-Path $dir 'error.txt') -ErrorAction SilentlyContinue
[void][Windows.Forms.MessageBox]::Show("Not applied: $id`n$why",'Center Tweaks'); return }
$wrong = @($spec | Where-Object { [string][Microsoft.Win32.Registry]::GetValue($_.P, $_.N, $null) -ne [string]$_.V })
if ($wrong) { Log 'Not applied. Windows did not keep the setting.' } else { Log 'Applied. Restart to finish.' }
}
function Get-Plan { [regex]::Match([string](powercfg /getactivescheme), '[0-9a-f-]{36}').Value }
function Toggle-Cores {
$f = Join-Path $dir 'cores.txt'
if (Test-Path $f) {
$plan,$old = Get-Content $f
powercfg -setacvalueindex $plan SUB_PROCESSOR CPMINCORES $old
powercfg /setactive (Get-Plan); Remove-Item $f; Log 'Core parking restored.'; return
}
$plan = Get-Plan
$hex = [regex]::Matches([string](powercfg /qh $plan SUB_PROCESSOR CPMINCORES), '0x[0-9a-f]{8}')
if ($hex.Count -lt 2) { Log 'Could not read the current value. Nothing changed.'; return }
$plan, [Convert]::ToInt32($hex[$hex.Count-2].Value,16) | Set-Content $f
powercfg -setacvalueindex $plan SUB_PROCESSOR CPMINCORES 100
powercfg /setactive $plan; Log 'All CPU cores kept active on this power plan.'
}
function Undo-Ultimate {
$f = Join-Path $dir 'ultimate.txt'
if (-not (Test-Path $f)) { return }
$old,$new = Get-Content $f
powercfg /setactive $old; powercfg /delete $new; Remove-Item $f; Log 'Previous power plan restored.'
}
function Toggle-Ultimate {
if (Has 'ultimate.txt') { Undo-Ultimate; return }
if (Has 'newplan.txt') { Log 'Turn off "CPU Power" first.'; return }
if (Has 'coreplan.txt') { Log 'Press "Undo My Changes" first.'; return }
$old = Get-Plan
$new = [regex]::Match([string](powercfg /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61), '[0-9a-f-]{36}').Value
if (-not $new) { Log 'Ultimate Performance is not available on this PC.'; return }
$old,$new | Set-Content (Join-Path $dir 'ultimate.txt')
powercfg /setactive $new; Log 'Ultimate Performance on.'
}
function Clear-Ram {
if (-not ('Mem.Api' -as [type])) {
Add-Type -Namespace Mem -Name Api -MemberDefinition '[DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h);'
}
$before = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory
foreach ($proc in Get-Process) {
if ($proc.ProcessName -like 'Fortnite*' -or $proc.ProcessName -like 'EasyAntiCheat*') { continue }
try { [void][Mem.Api]::EmptyWorkingSet($proc.Handle) } catch {}
}
Start-Sleep 1
$mb = [math]::Max(0,[math]::Round(((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory - $before)/1KB))
Log "RAM cleaner freed about $mb MB. Apps will take some of it back."
}
function Add-AnimApi {
if ('Anim.Api' -as [type]) { return }
Add-Type -Namespace Anim -Name Api -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct INFO { public int cbSize; public int iMinAnimate; }
[DllImport("user32.dll", EntryPoint="SystemParametersInfo")] static extern bool Get(int a, int p, out int v, int f);
[DllImport("user32.dll", EntryPoint="SystemParametersInfo")] static extern bool Set(int a, int p, IntPtr v, int f);
[DllImport("user32.dll", EntryPoint="SystemParametersInfo")] static extern bool Win(int a, int p, ref INFO v, int f);
public static int GetClient() { int v; Get(0x1042, 0, out v, 0); return v; }
public static bool SetClient(int v) { return Set(0x1043, 0, (IntPtr)v, 3); }
public static int GetMin() { INFO i = new INFO(); i.cbSize = 8; Win(0x48, 8, ref i, 0); return i.iMinAnimate; }
public static bool SetMin(int v) { INFO i = new INFO(); i.cbSize = 8; i.iMinAnimate = v; return Win(0x49, 8, ref i, 3); }
'@
}
function Toggle-Animations {
$f = Join-Path $dir 'anim.json'
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
try {
Add-AnimApi
if (Test-Path $f) {
$o = Get-Content $f -Raw | ConvertFrom-Json
[void][Anim.Api]::SetClient($o.Client); [void][Anim.Api]::SetMin($o.Min)
if ($null -eq $o.Taskbar) { Remove-ItemProperty $key -Name TaskbarAnimations -ErrorAction SilentlyContinue }
else { Set-ItemProperty $key -Name TaskbarAnimations -Value $o.Taskbar -Type DWord }
Remove-Item $f; Log 'Windows animations restored.'; return
}
@{Client=[Anim.Api]::GetClient(); Min=[Anim.Api]::GetMin(); Taskbar=(Get-ItemProperty $key).TaskbarAnimations} | ConvertTo-Json | Set-Content $f
$ok = [Anim.Api]::SetClient(0); $ok = [Anim.Api]::SetMin(0) -and $ok
Set-ItemProperty $key -Name TaskbarAnimations -Value 0 -Type DWord
if ($ok) { Log 'Windows animations disabled.' } else { Log 'Could not turn off every animation.' }
} catch { Log 'Could not change animations.' }
}
function Add-NvApi {
if ('Nv.Drs' -as [type]) { return }
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Nv {
public static class Drs {
[DllImport("nvapi64.dll", EntryPoint="nvapi_QueryInterface", CallingConvention=CallingConvention.Cdecl)] static extern IntPtr Q64(uint id);
[DllImport("nvapi.dll", EntryPoint="nvapi_QueryInterface", CallingConvention=CallingConvention.Cdecl)] static extern IntPtr Q32(uint id);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int NoArg();
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int OutHandle(out IntPtr a);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int OneHandle(IntPtr a);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Profile(IntPtr s, out IntPtr p);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int GetFn(IntPtr s, IntPtr p, uint id, IntPtr setting);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int SetFn(IntPtr s, IntPtr p, IntPtr setting);
[UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DelFn(IntPtr s, IntPtr p, uint id);
const int Size = 12320, NotFound = -160;
static T Fn<T>(uint id) where T : class {
IntPtr p = IntPtr.Size == 8 ? Q64(id) : Q32(id);
if (p == IntPtr.Zero) throw new Exception("NVAPI function missing");
return Marshal.GetDelegateForFunctionPointer(p, typeof(T)) as T;
}
static void Check(int code) { if (code != 0) throw new Exception("NVAPI error " + code); }
static IntPtr NewSetting() {
IntPtr m = Marshal.AllocHGlobal(Size);
Marshal.Copy(new byte[Size], 0, m, Size);
Marshal.WriteInt32(m, 0, Size | 0x10000);
return m;
}
delegate long Work(IntPtr session, IntPtr profile);
static long Run(Work work) {
Check(Fn<NoArg>(0x0150E828)());
IntPtr s;
Check(Fn<OutHandle>(0x0694D52E)(out s));
try {
Check(Fn<OneHandle>(0x375DBD6B)(s));
IntPtr p;
Check(Fn<Profile>(0xDA8466A0)(s, out p));
return work(s, p);
} finally { Fn<OneHandle>(0xDAD9CFF8)(s); }
}
// value in the global profile, or -1 when nobody has set one. userOnly skips driver defaults.
static long Get(uint id, bool userOnly) {
return Run(delegate(IntPtr s, IntPtr p) {
IntPtr m = NewSetting();
try {
int code = Fn<GetFn>(0x73BF8338)(s, p, id, m);
if (code == NotFound) return -1;
Check(code);
if (userOnly && (Marshal.ReadInt32(m, 4112) != 0 || Marshal.ReadInt32(m, 4108) == 3)) return -1;
return (uint)Marshal.ReadInt32(m, 8220);
} finally { Marshal.FreeHGlobal(m); }
});
}
public static long UserValue(uint id) { return Get(id, true); }
public static long Value(uint id) { return Get(id, false); }
public static void Write(uint id, uint value) {
Run(delegate(IntPtr s, IntPtr p) {
IntPtr m = NewSetting();
try {
Marshal.WriteInt32(m, 4100, (int)id);
Marshal.WriteInt32(m, 8220, unchecked((int)value));
Check(Fn<SetFn>(0x577DD202)(s, p, m));
Check(Fn<OneHandle>(0xFCBC7E14)(s));
return 0;
} finally { Marshal.FreeHGlobal(m); }
});
}
public static void Restore(uint id, long old) {
if (old >= 0) { Write(id, (uint)old); return; }
Run(delegate(IntPtr s, IntPtr p) {
int code = Fn<DelFn>(0xE4A26362)(s, p, id);
if (code != NotFound) Check(code);
Check(Fn<OneHandle>(0xFCBC7E14)(s));
return 0;
});
}
}
}
'@
}
function Toggle-Nvidia($name,$id,$value) {
$f = Join-Path $dir "nv_$name.json"
try {
Add-NvApi
if (Test-Path $f) {
$saved = Get-Content $f -Raw | ConvertFrom-Json
[Nv.Drs]::Restore($saved.Id, $saved.Old); Remove-Item $f
Log 'NVIDIA setting restored.'; return
}
@{Id=$id; Old=[Nv.Drs]::UserValue($id)} | ConvertTo-Json | Set-Content $f
try { [Nv.Drs]::Write($id, $value) } catch { Remove-Item $f; throw }
if ([Nv.Drs]::Value($id) -eq $value) { Log 'NVIDIA setting applied. Restart your game.' }
else { Log 'Could not confirm the NVIDIA setting.' }
} catch { Log 'Could not change it. This needs an NVIDIA graphics card and driver.' }
}
function Undo-Nvidia {
foreach ($f in @(Get-ChildItem $dir -Filter 'nv_*.json')) {
try {
Add-NvApi
$saved = Get-Content $f.FullName -Raw | ConvertFrom-Json
[Nv.Drs]::Restore($saved.Id, $saved.Old); Remove-Item $f.FullName
Log 'NVIDIA setting restored.'
} catch { Log 'Could not restore an NVIDIA setting.' }
}
}
function Remove-Contents($paths) {
$freed = 0
foreach ($p in $paths) {
if (-not (Test-Path -LiteralPath $p)) { continue }
foreach ($file in @(Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue)) {
$size = $file.Length
try { Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop; $freed += $size } catch {}
}
}
[math]::Round($freed / 1MB)
}
function Clear-Temp {
if (-not (Ask "Delete temporary files and the Windows Update download cache?`nClose installers first. Windows will ask for admin permission.")) { return }
Log 'Cleaning, this can take a minute...'; $form.Refresh()
$mb = Remove-Contents @($env:TEMP)
Log "Your temp folder: freed $mb MB. Files in use were skipped."
$code = Run-Admin (@'
Stop-Service wuauserv, bits -Force -ErrorAction SilentlyContinue
foreach ($p in "$env:SystemRoot\Temp", "$env:SystemRoot\SoftwareDistribution\Download") {
Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}
Start-Service bits, wuauserv -ErrorAction SilentlyContinue
exit 0
'@)
if ($code -eq 0) { Log 'System temp and update cache cleaned.' } else { Log 'System folders were not cleaned.' }
}
function Clear-Bin {
if (-not (Ask "Permanently delete everything in the Recycle Bin on all drives?`nThis cannot be undone.")) { return }
try { Clear-RecycleBin -Force -ErrorAction Stop; Log 'Recycle Bin emptied. Space freed.' }
catch { Log 'Could not empty it. It may already be empty.' }
}
function Clear-Dns {
$p = Start-Process ipconfig.exe -ArgumentList '/flushdns' -WindowStyle Hidden -PassThru -Wait
if ($p.ExitCode -eq 0) { Log 'DNS cache flushed. Applied.' } else { Log 'Could not flush the DNS cache.' }
}
function Reset-Network {
if (-not (Ask "Reset Winsock and TCP/IP to Windows defaults?`nCustom IP settings are lost and VPN apps may need reinstalling. Restart afterwards.")) { return }
$code = Run-Admin (@'
netsh winsock reset
$bad = $LASTEXITCODE
netsh int ip reset
exit $bad
'@)
if ($code -eq 0) { Log 'Network reset applied. Restart your PC.' } else { Log 'Could not reset the network.' }
}
function Restart-Explorer {
if (-not (Ask "Restart the taskbar and desktop?`nOpen folder windows will close.")) { return }
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep 3
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
Log 'Explorer restarted. Visual settings are applied.'
}
function Clear-Shaders {
if (-not (Ask "Delete DirectX, NVIDIA and AMD shader caches?`nClose your games first. They rebuild on next launch.")) { return }
$local = $env:LOCALAPPDATA
$mb = Remove-Contents @("$local\D3DSCache", "$local\NVIDIA\DXCache", "$local\NVIDIA\GLCache",
"$local\AMD\DxCache", "$local\AMD\DxcCache", "$local\AMD\GLCache", "$local\AMD\VkCache",
"$env:USERPROFILE\AppData\LocalLow\NVIDIA\PerDriverVersion\DXCache")
Log "Shader caches cleared, freed $mb MB."
}
function Start-Trim {
Log 'Running TRIM, this can take a few minutes...'; $form.Refresh()
$code = Run-Admin (@'
try { Optimize-Volume -DriveLetter $env:SystemDrive[0] -ReTrim -ErrorAction Stop; exit 0 } catch { exit 1 }
'@)
if ($code -eq 0) { Log 'TRIM applied to your system drive.' } else { Log 'TRIM was not applied. The drive may not be an SSD.' }
}
function Undo-All {
Undo-Nvidia
if (Has 'anim.json') { Toggle-Animations }
if (Has 'cores.txt') { Toggle-Cores }
Undo-CorePlan
Undo-Ultimate
if (Has 'cores.txt') { Toggle-Cores }
Undo-Reg @('svchost','cloudsync','delivery','games','priority','ntfs','nic','throttle','nagle','llmnr','bgapps','edge','gamepriority','powerthrottle','hags','mpo','epic')
Undo-Reg @($userTweaks)
Undo-Cpu
Undo-Game
Undo-Admin
if ((Test-Path $iniBak) -and -not (Get-Process 'FortniteClient*' -ErrorAction SilentlyContinue)) {
Copy-Item $iniBak $ini -Force; Remove-Item $iniBak -Force
Log 'Old Fortnite settings restored.'
}
Log 'Undo finished.'
}
function Undo-CorePlan {
$f = Join-Path $dir 'coreplan.txt'
if (-not (Test-Path $f)) { return }
$old,$new = Get-Content $f
powercfg /setactive $old; powercfg /delete $new; Remove-Item $f; Log 'Previous power plan restored.'
}
$priorityKey = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\PriorityControl'
function Get-Priority { [Microsoft.Win32.Registry]::GetValue($priorityKey,'Win32PrioritySeparation',$null) }
function Set-Priority($value) {
$file = Join-Path $dir 'tw_priority.json'
$restore = $value -eq 2
if (-not $restore -and -not (Has 'tw_priority.json')) {
ConvertTo-Json @(@{P=$priorityKey; N='Win32PrioritySeparation'; V=$value; K='DWord'; Old=(Get-Priority)}) | Set-Content $file
}
$code = Run-Admin @"
try { [Microsoft.Win32.Registry]::SetValue('$priorityKey','Win32PrioritySeparation',$value,'DWord'); exit 0 } catch { exit 1 }
"@
if ($code -ne 0) { Log 'Priority was not changed.'; return }
if ($restore) { Remove-Item $file -ErrorAction SilentlyContinue; Log 'Windows default priority restored. Restart to finish.' }
else { Log "Win32 Priority changed to $value. Restart to finish." }
}
function Show-Priority {
switch (Show-Menu 'Win32 Priority' 'Short quantum (38)','Long, fixed (26)','Restore Windows Default') {
'Yes' { Set-Priority 38 }
'No' { Set-Priority 26 }
'Retry' { Set-Priority 2 }
}
}
function RGB($r,$g,$b) { [Drawing.Color]::FromArgb($r,$g,$b) }
$smooth = (New-Object Drawing.Text.InstalledFontCollection).Families.Name -contains 'Segoe UI Variable Text'
function Font($n,$s,$st='Regular') {
if ($n -eq 'Segoe UI' -and $smooth) { $n = 'Segoe UI Variable Text' } New-Object Drawing.Font($n,$s,[Drawing.FontStyle]'Bold') }
function Add-Control($type,$x,$y,$w,$h) {
$c = New-Object "Windows.Forms.$type"
$c.SetBounds($x,$y,$w,$h); $form.Controls.Add($c); $c
}
$black = RGB 9 5 12; $card = RGB 24 14 32; $blue = RGB 139 41 219; $grey = RGB 176 154 195; $white = [Drawing.Color]::White
$form = New-Object Windows.Forms.Form
$form.Text = 'Center Tweaks'; $form.ClientSize = New-Object Drawing.Size(1100,660)
$form.BackColor = $black; $form.ForeColor = $white
$form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false; $form.StartPosition = 'CenterScreen'
function Add-Label($x,$y,$w,$h,$text,$size,$style,$color) {
$l = Add-Control Label $x $y $w $h
$l.Text = $text; $l.Font = Font 'Segoe UI' $size $style; $l.ForeColor = $color; $l
}
$side = Add-Label 0 0 210 660 '' 9 'Regular' $white
$side.BackColor = RGB 15 8 20; $side.SendToBack()
$heading = Add-Label 228 70 460 28 'Optimize' 13 'Bold' $white
$active = Add-Label 228 104 460 34 '' 10 'Bold' $white
Set-Round $active $card $black
$frame = Add-Control Panel 702 300 382 344
$frame.Add_Paint({ param($sender,$e) Draw-Round $e.Graphics $sender.Width $sender.Height (RGB 24 14 32) })
$head = New-Object Windows.Forms.Label; $head.SetBounds(12,10,358,22); $head.Text = 'LIVE ACTIVITY'
$head.Font = Font 'Segoe UI' 10 'Bold'; $head.ForeColor = $blue; $head.BackColor = $card; $frame.Controls.Add($head)
$out = New-Object Windows.Forms.RichTextBox
$frame.Controls.Add($out); $out.Multiline = $true; $out.ReadOnly = $true; $out.ScrollBars = 'Vertical'; $out.WordWrap = $true
$out.BackColor = $card; $out.ForeColor = $white; $out.BorderStyle = 'None'; $out.Font = Font 'Consolas' 9
$out.SetBounds(12,38,358,294); $out.DetectUrls = $false
try {
Add-Type -Namespace Ux -Name Api -MemberDefinition '[DllImport("uxtheme.dll", CharSet=CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string id);'
[void][Ux.Api]::SetWindowTheme($out.Handle,'DarkMode_Explorer',$null)
} catch {}
function Draw-Round($gr,$w,$h,$color,$r=18) {
$gr.SmoothingMode = 'AntiAlias'; $gr.PixelOffsetMode = 'HighQuality'
$path = New-Object Drawing.Drawing2D.GraphicsPath
$path.AddArc(0,0,$r,$r,180,90); $path.AddArc($w-$r-1,0,$r,$r,270,90)
$path.AddArc($w-$r-1,$h-$r-1,$r,$r,0,90); $path.AddArc(0,$h-$r-1,$r,$r,90,90); $path.CloseFigure()
$br = New-Object Drawing.SolidBrush($color); $gr.FillPath($br,$path); $br.Dispose(); $path.Dispose()
}
function Mix($a,$b,$k) { RGB ([int]($a.R + ($b.R - $a.R) * $k)) ([int]($a.G + ($b.G - $a.G) * $k)) ([int]($a.B + ($b.B - $a.B) * $k)) }
function Draw-Text($gr,$text,$font,$color,$w,$h) {
$gr.TextRenderingHint = 'AntiAliasGridFit'
$sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
$br = New-Object Drawing.SolidBrush($color)
$gr.DrawString($text,$font,$br,(New-Object Drawing.RectangleF(0,0,$w,$h)),$sf); $br.Dispose(); $sf.Dispose()
}
$script:selected = 'Home'
$hovers = New-Object Collections.ArrayList
$icons = @{
'Settings' = 'L 8 2 12 2 13 5 16 4 18 8 15 10 18 12 16 16 13 15 12 18 8 18 7 15 4 16 2 12 5 10 2 8 4 4 7 5 8 2;L 8 8 12 8 12 12 8 12 8 8'
'Debloat' = 'L 3 5 17 5;L 7 5 7 2 13 2 13 5;L 5 5 6 18 14 18 15 5;L 8 8 8 15;L 12 8 12 15'
'Internet' = 'L 4 13 4 18;L 10 8 10 18;L 16 2 16 18'
'Home' = 'L 2 10 10 2 18 10;L 4 9 4 18 16 18 16 9;L 8 18 8 12 12 12 12 18'
'Optimize' = 'L 11 1 4 11 9 11 8 19 16 8 11 8 11 1'
'Network' = 'E 2 2 16 16;E 6 2 8 16;L 2 10 18 10'
'Mouse' = 'E 5 1 10 18;L 10 4 10 8'
'Tools' = 'L 15 8 12 8 12 5 15 2 11 2 9 4 9 8 2 15 2 17 3 18 5 18 12 11 16 11 18 9 18 5 15 8'
'Restore Point' = 'A 3 3 14 14 -60 300;L 13 1 14 5 10 6;L 10 7 10 11 13 12'
'CPU Usage by App' = 'R 5 5 10 10;L 8 1 8 5;L 12 1 12 5;L 8 15 8 19;L 12 15 12 19;L 1 8 5 8;L 1 12 5 12;L 15 8 19 8;L 15 12 19 12'
'Background Apps' = 'R 2 6 11 11;L 7 6 7 2 18 2 18 13 13 13'
'RAM Cleaner' = 'R 1 5 18 8;L 5 8 5 10;L 10 8 10 10;L 15 8 15 10;L 4 13 4 16;L 8 13 8 16;L 12 13 12 16;L 16 13 16 16'
'Speed Checklist' = 'L 1 5 3 7 7 3;L 10 5 19 5;L 1 14 3 16 7 12;L 10 14 19 14'
'Undo My Changes' = 'L 7 3 3 7 7 11;L 3 7 12 7;A 7 7 10 10 -90 180;L 12 17 7 17'
}
function Draw-Icon($gr,$spec,$x,$y) {
$pen = New-Object Drawing.Pen([Drawing.Color]::White,1.8)
$pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
$gr.TranslateTransform($x,$y)
foreach ($part in $spec.Split(';')) {
$p = $part.Split(' '); $n = [single[]]($p[1..($p.Count - 1)])
switch ($p[0]) {
'R' { $gr.DrawRectangle($pen,$n[0],$n[1],$n[2],$n[3]) }
'E' { $gr.DrawEllipse($pen,$n[0],$n[1],$n[2],$n[3]) }
'A' { $gr.DrawArc($pen,$n[0],$n[1],$n[2],$n[3],$n[4],$n[5]) }
'L' { $pts = for ($i = 0; $i -lt $n.Count; $i += 2) { New-Object Drawing.PointF($n[$i],$n[$i+1]) }; $gr.DrawLines($pen,[Drawing.PointF[]]$pts) }
}
}
$gr.ResetTransform(); $pen.Dispose()
}
function Set-Round($c,$fill,$behind) {
$hot = if ($c.Width -gt 100) { RGB 139 41 219 } else { RGB 60 17 96 }
$c.Tag = @{Fill=$fill; Behind=$behind; Hot=$hot; K=0.0}
[void]$hovers.Add($c)
$c.Add_Paint({
param($sender,$e)
$t = $sender.Tag; $gr = $e.Graphics; $w = $sender.Width; $h = $sender.Height
$on = $sender.Text -eq $script:selected
$k = if ($on) { 1 } else { $t.K }
$gr.Clear($t.Behind)
Draw-Round $gr $w $h (Mix (RGB 81 46 110) (RGB 203 140 255) $k) 20
$gr.TranslateTransform(1.5,1.5)
Draw-Round $gr ($w - 3) ($h - 3) (Mix $t.Fill $t.Hot $k) 17
$gr.ResetTransform()
if ($on) { $gr.TranslateTransform(9,11); Draw-Round $gr 4 ($h - 22) ([Drawing.Color]::White) 4; $gr.ResetTransform() }
$spec = $icons[$sender.Text]
if ($spec) {
$ix = if ($t.Tab) { 17 } else { 19 }; $tx = if ($t.Tab) { 40 } else { 45 }
Draw-Icon $gr $spec $ix (($h - 20) / 2)
$gr.TextRenderingHint = 'AntiAliasGridFit'
$sf = New-Object Drawing.StringFormat; $sf.LineAlignment = 'Center'; $sf.FormatFlags = 'NoWrap'
$gr.DrawString((T $sender.Text),$sender.Font,[Drawing.Brushes]::White,(New-Object Drawing.RectangleF($tx,0,($w - $tx),$h)),$sf); $sf.Dispose()
} else { Draw-Text $gr (T $sender.Text) $sender.Font ([Drawing.Color]::White) $w $h }
})
}
$gauges = @{}
foreach ($c in @(@('CPU',702,104,382,96,74,222,110,298,14,68),@('GPU',702,208,187,84,160,70,235,66,24,54),@('RAM',897,208,187,84,255,159,28,66,24,54))) {
$g = Add-Control Panel $c[1] $c[2] $c[3] $c[4]
$g.BackColor = $black; $g.Tag = @{Name=$c[0]; Value=0; Shown=0.0; Color=(RGB $c[5] $c[6] $c[7]); X=$c[8]; Y=$c[9]; D=$c[10]; Log=@()}
$g.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $t = $sender.Tag; $v = $t.Shown; $d = $t.D
$gr.SmoothingMode = 'AntiAlias'; $gr.PixelOffsetMode = 'HighQuality'
Draw-Round $gr $sender.Width $sender.Height (RGB 24 14 32)
$gr.TextRenderingHint = 'AntiAliasGridFit'
$back = New-Object Drawing.Pen((RGB 63 43 80),7); $front = New-Object Drawing.Pen($t.Color,7)
$front.StartCap = 'Round'; $front.EndCap = 'Round'
$gr.DrawArc($back,$t.X,$t.Y,$d,$d,0,360)
if ($v -gt 0) {
if ($t.Name -eq 'CPU') { foreach ($w in 17,12) {
$glow = New-Object Drawing.Pen([Drawing.Color]::FromArgb(35,$t.Color),$w); $glow.StartCap = 'Round'; $glow.EndCap = 'Round'
$gr.DrawArc($glow,$t.X,$t.Y,$d,$d,-90,[single](3.6*$v)); $glow.Dispose()
} }
$gr.DrawArc($front,$t.X,$t.Y,$d,$d,-90,[single](3.6*$v))
}
$sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
$gr.DrawString("$($t.Name) USAGE",(Font 'Segoe UI' 8 'Bold'),[Drawing.Brushes]::White,10,6)
$gr.DrawString("$([int]$v)%",(Font 'Segoe UI' 11 'Bold'),[Drawing.Brushes]::White,(New-Object Drawing.RectangleF($t.X,$t.Y,$d,$d)),$sf)
if ($t.Name -eq 'CPU' -and $t.Log.Count -gt 1) {
$front.Width = 2; $front.LineJoin = 'Round'
$n = 0; $pts = foreach ($p in $t.Log) { New-Object Drawing.PointF((14 + 9 * $n),(84 - 0.54 * $p)); $n++ }
foreach ($w in 12,8,5) {
$glow = New-Object Drawing.Pen([Drawing.Color]::FromArgb(35,$t.Color),$w); $glow.LineJoin = 'Round'; $glow.StartCap = 'Round'; $glow.EndCap = 'Round'
$gr.DrawCurve($glow,[Drawing.PointF[]]$pts,0.3); $glow.Dispose()
}
$front.StartCap = 'Round'; $front.EndCap = 'Round'
$gr.DrawCurve($front,[Drawing.PointF[]]$pts,0.3)
$halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(70,$t.Color))
$gr.FillEllipse($halo,[single]($pts[-1].X - 8),[single]($pts[-1].Y - 8),16,16); $halo.Dispose()
$br = New-Object Drawing.SolidBrush($t.Color)
$gr.FillEllipse($br,[single]($pts[-1].X - 4),[single]($pts[-1].Y - 4),8,8); $br.Dispose()
}
$back.Dispose(); $front.Dispose()
})
$gauges[$c[0]] = $g
}
$stats = [hashtable]::Synchronized(@{CPU=0; GPU=0; RAM=0; N=0; Cores=@(); Name=''; Spec=''; MemText='-'; Uptime='-'; Procs=0})
$sampler = [powershell]::Create()
[void]$sampler.AddScript({
param($stats)
$tick = 0
while ($true) {
$clock = [Diagnostics.Stopwatch]::StartNew()
try {
$all = @(Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation)
$stats.CPU = [math]::Min(100, [int]($all | Where-Object { $_.Name -eq '_Total' }).PercentProcessorUtility)
$stats.Cores = @($all | Where-Object { $_.Name -notmatch '_Total' } | Sort-Object { [version]($_.Name -replace ',','.') } | ForEach-Object { [math]::Min(100, [int]$_.PercentProcessorUtility) })
} catch {}
try {
$sum = @{}
foreach ($e in Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction Stop) { $sum[($e.Name -replace '^pid_\d+_','')] += [double]$e.UtilizationPercentage }
$stats.GPU = [math]::Min(100, [int]($sum.Values | Measure-Object -Maximum).Maximum)
} catch {}
try {
$o = Get-CimInstance Win32_OperatingSystem
$stats.RAM = [int](100 - 100 * $o.FreePhysicalMemory / $o.TotalVisibleMemorySize)
$stats.MemText = '{0:N1} GB' -f (($o.TotalVisibleMemorySize - $o.FreePhysicalMemory) / 1MB)
} catch {}
$stats.N++
if ($tick++ % 5 -eq 0) {
try {
$up = (Get-Date) - $o.LastBootUpTime
$stats.Uptime = '{0}d {1}h' -f $up.Days, $up.Hours
$stats.Procs = @(Get-Process).Count
if (-not $stats.Name) {
$stats.Name = ([string](Get-CimInstance Win32_Processor | Select-Object -First 1).Name).Trim()
$gb = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$video = (Get-CimInstance Win32_VideoController | Select-Object -First 1).Name
$stats.Spec = "$([Environment]::ProcessorCount) threads  |  $gb GB RAM  |  $video"
}
} catch {}
}
Start-Sleep -Milliseconds ([math]::Max(100, 1000 - $clock.ElapsedMilliseconds))
}
}).AddArgument($stats)
[void]$sampler.BeginInvoke()
$script:seen = 0
function Update-Gauges {
if ($stats.N -eq $script:seen) { return }
$script:seen = $stats.N
foreach ($n in 'CPU','GPU','RAM') { $gauges[$n].Tag.Value = $stats[$n] }
foreach ($k in 'CPU','GPU') { $t = $gauges[$k].Tag; $t.Log = @($t.Log + $t.Value | Select-Object -Last 30) }
$gauges.CPU.Invalidate()
foreach ($p in $homeHead,$coreCard,$historyCard,$statCard) { if ($p.Visible) { $p.Invalidate() } }
}
function Add-SpeedApi {
if ('CT.SpeedTest' -as [type]) { return }
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Threading;
namespace CT {
public class SpeedTest {
public double Down = -1, Up = -1, Idle = -1, BusyDown = -1, BusyUp = -1;
public volatile int Phase;   // 0 ready, 1 latency, 2 download, 3 upload, 4 done
public volatile string Error;
readonly List<double> down = new List<double>(), up = new List<double>();
long bytes;
volatile bool stop;
public double[] GetDown() { lock (down) return down.ToArray(); }
public double[] GetUp() { lock (up) return up.ToArray(); }
public void Start() {
Phase = 1;
Thread t = new Thread(Run); t.IsBackground = true; t.Start();
}
void Run() {
try {
ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;
ServicePointManager.DefaultConnectionLimit = 32;
ServicePointManager.Expect100Continue = false;
List<double> idle = new List<double>();
for (int i = 0; i < 10; i++) { AddPing(idle); Thread.Sleep(150); }
Idle = Median(idle);
Phase = 2; Down = Measure(false, down, out BusyDown);
Phase = 3; Up = Measure(true, up, out BusyUp);
if (Down < 0 || Up < 0) Error = "Could not reach the test server. Try again in a minute.";
} catch (Exception ex) { Error = ex.Message; }
Phase = 4;
}
static void AddPing(List<double> list) {
try {
using (Ping p = new Ping()) {
PingReply r = p.Send("1.1.1.1", 1000);
if (r.Status == IPStatus.Success) list.Add(r.RoundtripTime);
}
} catch { }
}
static double Median(List<double> list) {
if (list.Count == 0) return -1;
list.Sort();
return list[list.Count / 2];
}
double Measure(bool upload, List<double> trace, out double busy) {
stop = false;
Interlocked.Exchange(ref bytes, 0);
List<Thread> workers = new List<Thread>();
for (int i = 0; i < 6; i++) {
Thread t = new Thread(delegate() { if (upload) Send(); else Receive(); });
t.IsBackground = true; t.Start(); workers.Add(t);
}
List<double> pings = new List<double>();
Thread pinger = new Thread(delegate() {
Thread.Sleep(2000);
while (!stop) { AddPing(pings); Thread.Sleep(300); }
});
pinger.IsBackground = true; pinger.Start();
Stopwatch sw = Stopwatch.StartNew();
long last = 0, startBytes = 0;
double lastTime = 0, startTime = 0;
while (sw.Elapsed.TotalSeconds < 10) {
Thread.Sleep(250);
double now = sw.Elapsed.TotalSeconds;
long total = Interlocked.Read(ref bytes);
lock (trace) trace.Add((total - last) * 8 / 1e6 / (now - lastTime));
last = total; lastTime = now;
if (startTime == 0 && now >= 2) { startTime = now; startBytes = total; }  // skip the ramp-up
}
double result = (last - startBytes) * 8 / 1e6 / (lastTime - startTime);
stop = true;
foreach (Thread t in workers) t.Join(3000);
pinger.Join(2000);
busy = Median(pings);
return last > startBytes ? result : -1;
}
void Receive() {
byte[] buffer = new byte[65536];
while (!stop) {
try {
HttpWebRequest req = (HttpWebRequest)WebRequest.Create("https://speed.cloudflare.com/__down?bytes=50000000");
req.Timeout = 5000; req.ReadWriteTimeout = 5000;
using (WebResponse res = req.GetResponse())
using (Stream s = res.GetResponseStream()) {
int n;
while (!stop && (n = s.Read(buffer, 0, buffer.Length)) > 0) Interlocked.Add(ref bytes, n);
if (stop) req.Abort();
}
} catch { Thread.Sleep(300); }
}
}
void Send() {
byte[] buffer = new byte[65536];
new Random().NextBytes(buffer);
const int size = 16 * 1024 * 1024;
while (!stop) {
try {
HttpWebRequest req = (HttpWebRequest)WebRequest.Create("https://speed.cloudflare.com/__up");
req.Method = "POST"; req.ContentType = "application/octet-stream";
req.AllowWriteStreamBuffering = false; req.ContentLength = size;
req.Timeout = 30000; req.ReadWriteTimeout = 10000;
Stream s = req.GetRequestStream();
for (int sent = 0; sent < size && !stop; sent += buffer.Length) {
s.Write(buffer, 0, buffer.Length);
Interlocked.Add(ref bytes, buffer.Length);
}
if (stop) { req.Abort(); return; }
s.Close();
req.GetResponse().Close();
} catch { Thread.Sleep(300); }
}
}
}
}
'@
}
$script:speed = $null
function Draw-Trace($gr,$values,$color,$x,$y,$wide,$tall) {
$base = New-Object Drawing.Pen((RGB 63 43 80),1); $gr.DrawLine($base,$x,($y + $tall),($x + $wide),($y + $tall)); $base.Dispose()
if ($values.Count -lt 2) { return }
$max = [math]::Max(1,($values | Measure-Object -Maximum).Maximum) * 1.15
$pts = [Drawing.PointF[]]@(for ($i = 0; $i -lt $values.Count; $i++) {
New-Object Drawing.PointF([single]($x + $wide * [math]::Min(1,$i / 39)), [single]($y + $tall - $tall * $values[$i] / $max))
})
$area = [Drawing.PointF[]](@($pts) + (New-Object Drawing.PointF($pts[-1].X,($y + $tall))) + (New-Object Drawing.PointF($x,($y + $tall))))
$fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(60,$color)); $gr.FillPolygon($fill,$area); $fill.Dispose()
$pen = New-Object Drawing.Pen($color,2.5); $pen.LineJoin = 'Round'; $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
$gr.DrawCurve($pen,$pts,0.3); $pen.Dispose()
}
$netPanel = Add-Control Panel 120 150 425 300
$netPanel.BackColor = $black; $netPanel.Visible = $false
$netPanel.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.SmoothingMode = 'AntiAlias'
Draw-Card $gr $sender.Width $sender.Height
$gr.TextRenderingHint = 'AntiAliasGridFit'
$sp = $script:speed
$gr.DrawString('Internet Speed',(Font 'Segoe UI' 12),[Drawing.Brushes]::White,14,11)
foreach ($row in @(@('Download',(RGB 235 60 70),52), @('Upload',(RGB 182 111 240),164))) {
$isDown = $row[0] -eq 'Download'; $y = $row[2]
$trace = @(); $result = -1; $busy = $false
if ($sp) {
$trace = if ($isDown) { $sp.GetDown() } else { $sp.GetUp() }
$result = if ($isDown) { $sp.Down } else { $sp.Up }
$busy = $sp.Phase -eq $(if ($isDown) { 2 } else { 3 })
}
$text = if ($result -ge 0) { '{0:N1} Mbps' -f $result } elseif ($busy -and $trace.Count) { '{0:N1} Mbps' -f $trace[-1] } else { '-- Mbps' }
$gr.DrawString($row[0],(Font 'Segoe UI' 9),[Drawing.Brushes]::White,14,$y)
$sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Far'
$gr.DrawString($text,(Font 'Segoe UI' 11),[Drawing.Brushes]::White,(New-Object Drawing.RectangleF(200,($y - 2),211,24)),$sf); $sf.Dispose()
Draw-Trace $gr $trace $row[1] 16 ($y + 26) 393 74
}
$status = if (-not $sp) { 'Press RUN TEST (uses a lot of data).' } elseif ($sp.Error) { 'Test failed. Try again in a minute.' }
else { @('','Checking latency...','Testing download...','Testing upload...','Done. Tested against Cloudflare.')[$sp.Phase] }
$gr.DrawString($status,(Font 'Segoe UI' 8),[Drawing.Brushes]::Thistle,16,276)
})
$pingPanel = Add-Control Panel 555 150 425 300
$pingPanel.BackColor = $black; $pingPanel.Visible = $false
$pingPanel.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.SmoothingMode = 'AntiAlias'
Draw-Card $gr $sender.Width $sender.Height
$gr.TextRenderingHint = 'AntiAliasGridFit'
$sp = $script:speed
$gr.DrawString('Latency',(Font 'Segoe UI' 12),[Drawing.Brushes]::White,14,11)
$idle = -1; $d = -1; $u = -1
if ($sp) { $idle = $sp.Idle; $d = $sp.BusyDown; $u = $sp.BusyUp }
$max = [math]::Max(1,[math]::Max($idle,[math]::Max($d,$u)))
$x = 20
foreach ($col in @(@('Unloaded',$idle,(RGB 240 160 40)), @('Download active',$d,(RGB 126 60 180)), @('Upload active',$u,(RGB 182 111 240)))) {
$ms = $col[1]
$br = New-Object Drawing.SolidBrush($col[2])
$gr.FillEllipse($br,$x,44,10,10)
$gr.DrawString($col[0],(Font 'Segoe UI' 8),[Drawing.Brushes]::White,($x + 14),41)
$tall = 0
if ($ms -ge 0) { $tall = [int][math]::Max(18, 170 * $ms / $max)
$gr.TranslateTransform(($x + 14),(284 - $tall)); Draw-Round $gr 70 $tall $col[2] 16; $gr.ResetTransform() }
$text = if ($ms -lt 0) { '-- ms' } elseif ($col[0] -eq 'Unloaded') { "$ms ms" } elseif ($idle -ge 0) { '{0:+0;-0;+0} ms' -f ($ms - $idle) } else { "$ms ms" }
$gr.DrawString($text,(Font 'Segoe UI' 13),[Drawing.Brushes]::White,($x + 14),(256 - $tall))
$br.Dispose(); $x += 135
}
})
$netTimer = New-Object Windows.Forms.Timer; $netTimer.Interval = 200
$runTest = New-Object Windows.Forms.Button
$runTest.SetBounds(305,9,104,32); $runTest.Text = 'RUN TEST'; $runTest.FlatStyle = 'Flat'; $runTest.FlatAppearance.BorderSize = 0
$runTest.BackColor = RGB 139 41 219; $runTest.Font = Font 'Segoe UI' 9; $runTest.Cursor = 'Hand'
Set-Round $runTest (RGB 139 41 219) $card
$netPanel.Controls.Add($runTest)
$netTimer.Add_Tick({
$netPanel.Invalidate(); $pingPanel.Invalidate()
if ($script:speed.Phase -eq 4) { $netTimer.Stop(); $runTest.Text = 'RUN TEST'; $runTest.Enabled = $true }
})
$runTest.Add_Click({
$runTest.Enabled = $false; $runTest.Text = 'TESTING...'
try { Add-SpeedApi; $script:speed = New-Object CT.SpeedTest; $script:speed.Start(); $netTimer.Start() }
catch { $runTest.Enabled = $true; $runTest.Text = 'RUN TEST'; [void][Windows.Forms.MessageBox]::Show("Speed test could not start: $($_.Exception.Message)",'Center Tweaks') }
})
$topBar = Add-Control Panel 0 0 1100 64
$topBar.BackColor = $black
$topBar.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.InterpolationMode = 'HighQualityBicubic'; $gr.TextRenderingHint = 'AntiAliasGridFit'
if (-not $script:logo) {
$ico = $iconData   # already bytes; decoding it twice left the logo blank
$best = 0
for ($i = 0; $i -lt $ico[4]; $i++) { if ($ico[6 + 16 * $i] -ge $ico[6 + 16 * $best]) { $best = $i } }
$at = 6 + 16 * $best
$png = New-Object IO.MemoryStream($ico, [BitConverter]::ToInt32($ico,$at + 12), [BitConverter]::ToInt32($ico,$at + 8))
$script:logo = [Drawing.Image]::FromStream($png)
}
$gr.DrawImage($script:logo,14,14,36,36)
$gr.DrawString('CENTER',(Font 'Segoe UI' 11),[Drawing.Brushes]::White,56,13)
$br = New-Object Drawing.SolidBrush((RGB 160 89 219))
$gr.DrawString('TWEAKS',(Font 'Segoe UI' 8),$br,58,35); $br.Dispose()
$pen = New-Object Drawing.Pen((RGB 57 34 76),1); $gr.DrawLine($pen,0,63,1100,63); $pen.Dispose()
})
function Draw-Card($gr,$w,$h) {
$gr.SmoothingMode = 'AntiAlias'
Draw-Round $gr $w $h (RGB 57 34 76) 28
$gr.TranslateTransform(1,1); Draw-Round $gr ($w - 2) ($h - 2) (RGB 24 14 32) 26; $gr.ResetTransform()
$gr.TextRenderingHint = 'AntiAliasGridFit'
}
function Add-Card($x,$y,$w,$h) { $p = Add-Control Panel $x $y $w $h; $p.BackColor = $black; $p.Visible = $false; $p }
$homeHead = Add-Card 16 68 674 80
$homeHead.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.TextRenderingHint = 'AntiAliasGridFit'
$br = New-Object Drawing.SolidBrush((RGB 160 89 219))
$gr.DrawString('WELCOME TO CENTER TWEAKS',(Font 'Segoe UI' 9),$br,4,4); $br.Dispose()
$name = if ($stats.Name) { $stats.Name } else { 'Reading your PC...' }
$gr.DrawString($name,(Font 'Segoe UI' 17),[Drawing.Brushes]::White,1,23)
$gr.DrawString($stats.Spec,(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,4,58)
})
$coreCard = Add-Card 16 152 674 280
$coreCard.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $w = $sender.Width; $h = $sender.Height
Draw-Card $gr $w $h
$gr.DrawString('PER-CORE LOAD',(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,18,16)
$gr.DrawString('LIVE',(Font 'Segoe UI' 9),[Drawing.Brushes]::MediumSpringGreen,($w - 56),16)
$cores = @($stats.Cores)
if (-not $cores.Count) { return }
$slot = ($w - 36) / $cores.Count
$top = 50; $bottom = $h - 40
$area = New-Object Drawing.RectangleF(0,$top,$w,($bottom - $top))
$fill = New-Object Drawing.Drawing2D.LinearGradientBrush($area,(RGB 195 122 255),(RGB 116 16 198),[single]90)
$sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'
for ($i = 0; $i -lt $cores.Count; $i++) {
$x = [single](18 + $slot * $i + 2)
$bw = [single]($slot - 4)
$bh = [single][math]::Max(6, ($bottom - $top) * [math]::Min(100,$cores[$i]) / 100)
$r = [single][math]::Min(10, [math]::Min($bw, $bh))
$y = [single]($bottom - $bh)
$path = New-Object Drawing.Drawing2D.GraphicsPath
$path.AddArc($x,$y,$r,$r,180,90); $path.AddArc([single]($x + $bw - $r),$y,$r,$r,270,90)
$path.AddLine([single]($x + $bw),[single]$bottom,$x,[single]$bottom); $path.CloseFigure()
$gr.FillPath($fill,$path); $path.Dispose()
if ($slot -ge 30) { $gr.DrawString("$($cores[$i])%",(Font 'Segoe UI' 7),[Drawing.Brushes]::Thistle,[single]($x + $bw / 2),[single]($bottom + 8),$sf) }
}
$fill.Dispose(); $sf.Dispose()
})
$historyCard = Add-Card 16 440 674 208
$historyCard.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $w = $sender.Width; $h = $sender.Height
Draw-Card $gr $w $h
$gr.DrawString((T 'GPU HISTORY'),(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,18,16)
$gr.DrawString("$($stats.GPU)%",(Font 'Segoe UI' 11),[Drawing.Brushes]::White,($w - 62),12)
$log = @($gauges.GPU.Tag.Log)
if ($log.Count -lt 2) { return }
$top = 46; $bottom = $h - 18
$pts = [Drawing.PointF[]]@(for ($i = 0; $i -lt $log.Count; $i++) {
New-Object Drawing.PointF([single]($w - 18 - ($w - 36) * ($log.Count - 1 - $i) / 29), [single]($bottom - ($bottom - $top) * [math]::Min(100,$log[$i]) / 100))
})
$shape = [Drawing.PointF[]](@($pts) + (New-Object Drawing.PointF($pts[-1].X,$bottom)) + (New-Object Drawing.PointF($pts[0].X,$bottom)))
$area = New-Object Drawing.RectangleF(0,$top,$w,($bottom - $top))
$fill = New-Object Drawing.Drawing2D.LinearGradientBrush($area,[Drawing.Color]::FromArgb(120,128,18,219),[Drawing.Color]::FromArgb(5,128,18,219),[single]90)
$gr.FillPolygon($fill,$shape); $fill.Dispose()
foreach ($pair in @(@(9,40), @(5,70), @(2,255))) {
$pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb($pair[1],160,89,219),$pair[0]); $pen.LineJoin = 'Round'
$gr.DrawLines($pen,$pts); $pen.Dispose()
}
})
$statCard = Add-Card 702 300 382 150
$statCard.Add_Paint({
param($sender,$e)
$gr = $e.Graphics
Draw-Card $gr $sender.Width $sender.Height
$gr.DrawString('SYSTEM',(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,18,14)
$y = 42
foreach ($row in @(@('Tweaks',$active.Text), @('Memory in use',$stats.MemText), @('Uptime',$stats.Uptime), @('Processes',"$($stats.Procs)"))) {
$gr.DrawString($row[0],(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,18,$y)
$gr.DrawString($row[1],(Font 'Segoe UI' 10),[Drawing.Brushes]::White,160,($y - 1))
$y += 25
}
})
$actionCard = Add-Card 702 458 382 190
$actionCard.Add_Paint({
param($sender,$e)
Draw-Card $e.Graphics $sender.Width $sender.Height
$e.Graphics.DrawString('QUICK ACTIONS',(Font 'Segoe UI' 9),[Drawing.Brushes]::Thistle,18,12)
})
$timer = New-Object Windows.Forms.Timer; $timer.Interval = 16
$timer.Add_Tick({
Update-Gauges
foreach ($g in $gauges.Values) {
$t = $g.Tag; $gap = $t.Value - $t.Shown
if ($gap -ne 0) {
if ([math]::Abs($gap) -lt 0.5) { $t.Shown = $t.Value } else { $t.Shown += $gap * 0.15 }
$g.Invalidate()
}
}
})
$cards = @(
@{Title='Process Count Reduction'; Why='Groups Windows services. Small gain at most.'; On={ Has 'tw_svchost.json' }; Do={ Tweak 'svchost' }},
@{Label='ADJUST'; Title='Win32 Priority'; Why='Favors the active game.'; Do={ Show-Priority }},
@{Title='Cloud Sync Off'; Why='Stops Windows settings sync across devices.'; On={ Has 'tw_cloudsync.json' }; Do={ Tweak 'cloudsync' }},
@{Title='DO Solo Mode'; Why='Updates from Microsoft only, no peer-to-peer.'; On={ Has 'tw_delivery.json' }; Do={ Tweak 'delivery' }},
@{Title='Game Mode + Recording Off'; Why='Slight FPS gain if recording was on. Turn on.'; On={ Test-Path $backup }; Do={ Toggle-Game }},
@{Title='CPU Power (C-states file)'; Why='Possible slight FPS gain. Uses more power.'; On={ Has 'newplan.txt' }; Do={ Toggle-Cpu }},
@{Title='Kernel Memory Mitigations'; Why='Advanced boot setting. Check BitLocker first.'; On={ Has 'bcd.txt' }; Do={ if (Has 'bcd.txt') { Undo-Admin 'bcd.txt' } else { Set-Kernel } }},
@{Title='Search Indexing + SysMain Off'; Why='Less background disk activity. Slower searches.'; On={ Has 'services.json' }; Do={ if (Has 'services.json') { Undo-Admin 'services.json' } else { Disable-Services } }},
@{Title='Windows Update Blocker'; Why='Stops update restarts mid-game. Unblock weekly.'; Do={ Start-Blocker }},
@{Title='Disk Write Caching'; Why='Helps disk writes. Turn on if unticked.'; Do={ Open-WriteCache }},
@{Title='Game Scheduling Priority'; Why='Gives games more CPU scheduling share.'; On={ Has 'tw_games.json' }; Do={ Tweak 'games' }},
@{Title='Ethernet Power Saving Off'; Why='May stop connection dips. Restart needed.'; On={ Has 'tw_nic.json' }; Do={ Tweak 'nic' }},
@{Title='Keep All CPU Cores Active'; Why='Keeps cores ready. Uses more power.'; On={ Has 'cores.txt' }; Do={ Toggle-Cores }},
@{Title='NTFS Last Access Stamp Off'; Why='Fewer small disk writes. Turn on.'; On={ Has 'tw_ntfs.json' }; Do={ Tweak 'ntfs' }},
@{Title='Fast Keyboard Repeat'; Why='Faster key repeat when typing.'; On={ Has 'tw_keyboard.json' }; Do={ Tweak 'keyboard' }},
@{Title='Ultimate Performance Plan'; Why='Possible slight FPS gain. More heat.'; On={ Has 'ultimate.txt' }; Do={ Toggle-Ultimate }},
@{Title='Animation Effects Off'; Why='Turns off Windows animations right away.'; On={ Has 'anim.json' }; Do={ Toggle-Animations }},
@{Title='Transparency Effects Off'; Why='Solid window backgrounds. Sign out if unchanged.'; On={ Has 'tw_transparency.json' }; Do={ Tweak 'transparency' }},
@{Title='Remove Network Throttling'; Why='Lifts the network cap during media playback.'; On={ Has 'tw_throttle.json' }; Do={ Tweak 'throttle' }},
@{Title="Disable Nagle's Algorithm"; Why='May help some online games. Restart needed.'; On={ Has 'tw_nagle.json' }; Do={ Tweak 'nagle' }},
@{Title='Disable LLMNR Broadcasts'; Why='Blocks a common spoofing route. Restart needed.'; On={ Has 'tw_llmnr.json' }; Do={ Tweak 'llmnr' }},
@{Title='Remove Startup App Delay'; Why='Startup apps launch sooner after sign-in.'; On={ Has 'tw_startup.json' }; Do={ Tweak 'startup' }},
@{Title='Disable Background Apps'; Why='Stops Store apps running in the background.'; On={ Has 'tw_bgapps.json' }; Do={ Tweak 'bgapps' }},
@{Title='Faster App Shutdown'; Why='Less waiting on frozen apps. Save work first.'; On={ Has 'tw_shutdown.json' }; Do={ Tweak 'shutdown' }},
@{Title='Edge Background Off'; Why='Edge stops preloading and running once closed.'; On={ Has 'tw_edge.json' }; Do={ Tweak 'edge' }},
@{Title='Max GPU Power (NVIDIA)'; Why='Full GPU clocks in games. Uses more power.'; On={ Has 'nv_power.json' }; Do={ Toggle-Nvidia 'power' 0x1057EB71 1 }},
@{Title='Max Pre-Rendered Frames: 1'; Why='NVIDIA only. May lower input lag.'; On={ Has 'nv_frames.json' }; Do={ Toggle-Nvidia 'frames' 0x007BA09E 1 }},
@{Title='Threaded Optimization On'; Why='NVIDIA only. Affects OpenGL games.'; On={ Has 'nv_threaded.json' }; Do={ Toggle-Nvidia 'threaded' 0x20C1221E 1 }},
@{Title='Texture Filtering: Performance'; Why='NVIDIA only. Slightly lower quality.'; On={ Has 'nv_texture.json' }; Do={ Toggle-Nvidia 'texture' 0x00CE2691 20 }},
@{Tab='tools'; Label='RUN'; Title='Clean Temporary Files'; Why='Temp folders and update download cache.'; Do={ Clear-Temp }},
@{Tab='tools'; Label='RUN'; Title='Empty Recycle Bin'; Why='Permanently deletes its contents.'; Do={ Clear-Bin }},
@{Tab='tools'; Label='RUN'; Title='Flush DNS Cache'; Why='Fixes some connection problems.'; Do={ Clear-Dns }},
@{Tab='tools'; Label='RUN'; Title='Reset Network Stack'; Why='Winsock and TCP/IP defaults. Restart needed.'; Do={ Reset-Network }},
@{Tab='tools'; Label='RUN'; Title='Restart Explorer'; Why='Applies visual tweaks without signing out.'; Do={ Restart-Explorer }},
@{Tab='tools'; Label='RUN'; Title='Clear Shader Caches'; Why='Can fix stutter after driver updates.'; Do={ Clear-Shaders }},
@{Tab='tools'; Label='RUN'; Title='TRIM System SSD'; Why='Tells your SSD which blocks are free.'; Do={ Start-Trim }},
@{Tab='net'; Title='Find Best DNS Server'; Why='Tests DNS servers and switches to the fastest.'; On={ Has 'dns.json' }; Do={ if (Has 'dns.json') { Undo-Admin 'dns.json' } else { Find-Dns } }},
@{Tab='net'; Title='Disable NetBIOS'; Why='Turns off an old network protocol.'; On={ Has 'netbios.json' }; Do={ if (Has 'netbios.json') { Undo-Admin 'netbios.json' } else { Set-Network } }},
@{Tab='mouse'; Title='Enhance Pointer Precision Off'; Why='ON here turns acceleration off. Sign out to apply.'; On={ Has 'tw_mouse.json' }; Do={ Tweak 'mouse' }}
)
$list = Add-Control Panel 226 150 464 494; $list.AutoScroll = $true
$y = 0
foreach ($c in $cards) {
$box = New-Object Windows.Forms.Panel; $box.SetBounds(0,$y,440,76); $list.Controls.Add($box); $box.BackColor = $black
$box.Tag = 0.0; [void]$hovers.Add($box)
$box.Add_Paint({ param($sender,$e) $e.Graphics.Clear($black); Draw-Round $e.Graphics $sender.Width $sender.Height (RGB 57 34 76); $e.Graphics.TranslateTransform(1,1); Draw-Round $e.Graphics ($sender.Width - 2) ($sender.Height - 2) (Mix $card (RGB 120 36 189) $sender.Tag); $e.Graphics.ResetTransform() })
$t = New-Object Windows.Forms.Label; $t.SetBounds(14,12,344,24); $t.Text = $c.Title; $t.Font = Font 'Segoe UI' 11 'Bold'; $t.BackColor = $card
$d = New-Object Windows.Forms.Label; $d.SetBounds(14,42,344,22); $d.Text = $c.Why; $d.Font = Font 'Segoe UI' 9; $d.ForeColor = $grey; $d.BackColor = $card
if ($c.On) {
$b = New-Object Windows.Forms.Panel; $b.SetBounds(368,24,56,28); $b.Tag = $false; $b.BackColor = $card
$b.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.SmoothingMode = 'AntiAlias'
$col = if ($sender.Tag) { RGB 139 41 219 } else { RGB 78 62 90 }
$gr.PixelOffsetMode = 'HighQuality'
$k = $sender.Parent.Tag
if ($k -gt 0) {
$ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int](230 * $k),255,255,255),2)
$gr.DrawArc($ring,1,1,26,26,90,180); $gr.DrawArc($ring,28,1,26,26,270,180)
$gr.DrawLine($ring,14,1,41,1); $gr.DrawLine($ring,14,27,41,27); $ring.Dispose()
}
$br = New-Object Drawing.SolidBrush($col)
$gr.FillEllipse($br,0,0,27,27); $gr.FillEllipse($br,28,0,27,27); $gr.FillRectangle($br,14,0,28,28)
$kx = if ($sender.Tag) { 31 } else { 3 }
$gr.FillEllipse([Drawing.Brushes]::White,$kx,3,21,21)
$br.Dispose()
})
} else {
$b = New-Object Windows.Forms.Button; $b.SetBounds(360,22,66,32); $b.Text = if ($c.Label) { $c.Label } else { 'OPEN' }; $b.FlatStyle = 'Flat'
$b.FlatAppearance.BorderSize = 0; $b.Font = Font 'Segoe UI' 9 'Bold'; Set-Round $b (RGB 62 40 80) $card
}
if ($c.Title -eq 'Win32 Priority') { $c.WhyLabel = $d }
$b.Cursor = 'Hand'
$box.Controls.AddRange(@($t,$d,$b))
$c.Button = $b
$b.Add_Click($c.Do); $b.Add_Click({ Update-Cards })
$y += 83
}
function Update-Cards {
$n = 0
foreach ($c in $cards) {
if (-not $c.On) { continue }
$c.Button.Tag = [bool](& $c.On); if ($c.Button.Tag) { $n++ }
$c.Button.Invalidate()
}
$active.Text = "$n tweaks active"
foreach ($c in $cards) { if ($c.WhyLabel) { $c.WhyLabel.Text = "Favors the active game. Current: $(Get-Priority)" } }
}
foreach ($c in $cards) {
if ($c.Title -eq 'Ethernet Power Saving Off') { $c.Tab = 'net' }
elseif ($c.Title -eq 'Fast Keyboard Repeat') { $c.Tab = 'mouse' }
elseif (-not $c.Tab) { $c.Tab = 'pc' }
}
$flag = [Reflection.BindingFlags]'Instance,NonPublic'
foreach ($item in @($list) + @($list.Controls)) { [Windows.Forms.Control].GetProperty('DoubleBuffered',$flag).SetValue($item,$true,$null) }
$bloat = foreach ($g in @(
@('Microsoft apps','*Bing Search=Microsoft.BingSearch;*Get Help=Microsoft.GetHelp;*Microsoft 365 (Office)=Microsoft.MicrosoftOfficeHub;*Clipchamp=Clipchamp.Clipchamp;*Power Automate=Microsoft.PowerAutomateDesktop;*Dev Home=Microsoft.Windows.DevHome;Copilot=Microsoft.Copilot;Sticky Notes=Microsoft.MicrosoftStickyNotes;Camera=Microsoft.WindowsCamera;Notepad=Microsoft.WindowsNotepad;Paint=Microsoft.Paint;Snipping Tool=Microsoft.ScreenSketch;Windows Terminal=Microsoft.WindowsTerminal;Photos=Microsoft.Windows.Photos;Microsoft Store=Microsoft.WindowsStore;*News=Microsoft.BingNews;Weather=Microsoft.BingWeather;*Tips=Microsoft.Getstarted;*Solitaire=Microsoft.MicrosoftSolitaireCollection;*Feedback Hub=Microsoft.WindowsFeedbackHub;Maps=Microsoft.WindowsMaps;*Mixed Reality Portal=Microsoft.MixedReality.Portal;Microsoft To Do=Microsoft.Todos;*Cortana=Microsoft.549981C3F5F10;*3D Viewer=Microsoft.Microsoft3DViewer;Paint 3D=Microsoft.MSPaint'),
@('Media','*Movies & TV=Microsoft.ZuneVideo;Media Player=Microsoft.ZuneMusic;Sound Recorder=Microsoft.WindowsSoundRecorder;Clock & Alarms=Microsoft.WindowsAlarms'),
@('Communication','Mail & Calendar=microsoft.windowscommunicationsapps;Outlook (new)=Microsoft.OutlookForWindows;Microsoft Teams=MSTeams;Phone Link=Microsoft.YourPhone;*Quick Assist=MicrosoftCorporationII.QuickAssist'),
@('Xbox & gaming','Xbox Game Bar=Microsoft.XboxGamingOverlay;*Xbox speech overlay=Microsoft.XboxSpeechToTextOverlay;Xbox sign-in=Microsoft.XboxIdentityProvider'),
@('Sponsored','*LinkedIn=7EE7776C.LinkedInforWindows;*Candy Crush Saga=king.com.CandyCrushSaga;TikTok=BytedancePte.Ltd.TikTok'))) {
foreach ($e in $g[1].Split(';')) { $n,$id = $e.Split('='); @{Name=$n.TrimStart('*'); Id=$id; Cat=$g[0]; Rec=$n.StartsWith('*'); Here=$false; On=$false} }
}
$debloatPanel = Add-Control Panel 0 64 1100 596
$debloatPanel.BackColor = $black; $debloatPanel.Visible = $false
function DLabel($x,$y,$w,$h,$text,$size,$style,$color) { $l = Add-Label $x $y $w $h $text $size $style $color; $debloatPanel.Controls.Add($l); $l }
function DButton($x,$y,$w,$h,$text) {
$b = Add-Control Button $x $y $w $h; $b.Text = $text; $b.Font = Font 'Segoe UI' 9; $b.FlatStyle = 'Flat'; $b.Cursor = 'Hand'
$b.FlatAppearance.BorderColor = RGB 57 34 76; $b.BackColor = $card; $b.ForeColor = $white; $b.FlatAppearance.BorderSize = 0; $debloatPanel.Controls.Add($b)
$b.Add_Paint({
param($s,$e)
$gr = $e.Graphics; $gr.Clear($black); $gr.SmoothingMode = 'AntiAlias'; $gr.TextRenderingHint = 'AntiAliasGridFit'
Draw-Round $gr $s.Width $s.Height (RGB 81 46 110) 18
$gr.TranslateTransform(1,1); Draw-Round $gr ($s.Width - 2) ($s.Height - 2) $s.BackColor 16; $gr.ResetTransform()
Draw-Text $gr $s.Text.Replace('&&','&') $s.Font ([Drawing.Color]::White) $s.Width $s.Height
})
$b
}
$null = DLabel 16 4 200 18 'HEAVY TOOL' 8 'Bold' (RGB 160 89 219)
$null = DLabel 14 22 300 32 'Debloat' 16 'Bold' $white
$count = DLabel 16 54 600 20 '' 9 'Regular' $grey
$rescan = DButton 798 14 104 40 'Rescan'
$remove = DButton 910 14 174 40 'Remove 0 selected'; $remove.BackColor = RGB 128 32 206
$x = 16
foreach ($cat in 'All','Microsoft apps','Media','Communication','Xbox & gaming','Sponsored') {
$w = 24 + 8 * $cat.Length; $b = DButton $x 80 $w 30 $cat.Replace('&','&&'); $b.Tag = $cat; $x += $w + 4
$b.Add_Click({ param($s,$e) $script:bloatCat = $s.Tag; Show-Bloat })
}
$pill = Add-Control Panel 696 80 188 30; $debloatPanel.Controls.Add($pill)
$pill.Add_Paint({ param($s,$e) $e.Graphics.SmoothingMode = 'AntiAlias'; Draw-Round $e.Graphics 188 30 $card 18 })
$filter = Add-Control TextBox 706 87 168 18; $filter.BackColor = $card; $filter.ForeColor = $white; $filter.BorderStyle = 'None'; $debloatPanel.Controls.Add($filter); $filter.BringToFront()
$null = DLabel 646 87 52 20 'Filter' 9 'Regular' $grey
$recBtn = DButton 890 80 124 30 'Recommended'
$clearBtn = DButton 1022 80 62 30 'Clear'
$grid = Add-Control Panel 16 120 1074 468; $grid.AutoScroll = $true; $debloatPanel.Controls.Add($grid)
$grid.Add_MouseEnter({ [void]$grid.Focus() })
$script:bloatCat = 'All'
function Update-Count {
$n = @($bloat | Where-Object { $_.On }).Count
$remove.Text = "Remove $n selected"; $remove.Enabled = $n -gt 0
}
function Show-Bloat {
$grid.SuspendLayout(); $grid.AutoScrollPosition = New-Object Drawing.Point(0,0)
$i = 0
foreach ($a in @($bloat | Where-Object { $_.Here }) + @($bloat | Where-Object { -not $_.Here })) {
$show = ($script:bloatCat -eq 'All' -or $a.Cat -eq $script:bloatCat) -and $a.Name.ToLower().Contains($filter.Text.ToLower())
$a.Box.Visible = $show
if ($show) { $a.Box.Location = New-Object Drawing.Point((($i % 5) * 210), ([math]::Floor($i / 5) * 62)); $i++ }
$a.Box.Invalidate()
}
$grid.ResumeLayout(); Update-Count
}
foreach ($a in $bloat) {
$p = New-Object Windows.Forms.Panel; $p.Size = New-Object Drawing.Size(204,56); $p.Tag = $a; $a.Box = $p
[Windows.Forms.Control].GetProperty('DoubleBuffered',$flag).SetValue($p,$true,$null)
$p.Add_Paint({
param($s,$e)
$a = $s.Tag; $gr = $e.Graphics; $gr.SmoothingMode = 'AntiAlias'; $gr.TextRenderingHint = 'ClearTypeGridFit'
$edge = if ($a.On) { RGB 139 41 219 } else { RGB 46 29 60 }
Draw-Round $gr 204 56 $edge 14
$gr.TranslateTransform(1,1); Draw-Round $gr 202 54 (RGB 21 11 28) 13; $gr.ResetTransform()
$main = if ($a.Here) { $white } else { RGB 108 92 120 }
$br = New-Object Drawing.SolidBrush($main); $dim = New-Object Drawing.SolidBrush((RGB 135 105 160))
if ($a.Here) {
$fill = New-Object Drawing.SolidBrush($(if ($a.On) { RGB 139 41 219 } else { RGB 46 29 60 }))
$fill.Dispose(); $gr.TranslateTransform(12,20); Draw-Round $gr 16 16 $(if ($a.On) { RGB 139 41 219 } else { RGB 46 29 60 }) 8; $gr.ResetTransform()
if ($a.On) { $gr.DrawString([string][char]0x2713,(Font 'Segoe UI' 8 'Bold'),[Drawing.Brushes]::White,13,20) }
}
$fmt = New-Object Drawing.StringFormat; $fmt.Trimming = 'EllipsisCharacter'; $fmt.FormatFlags = 'NoWrap'
$gr.DrawString($a.Name,(Font 'Segoe UI' 9 'Bold'),$br,(New-Object Drawing.RectangleF(36,9,164,18)),$fmt)
$gr.DrawString($a.Cat,(Font 'Segoe UI' 8),$dim,36,30)
$state = if ($a.Here) { 'INSTALLED' } else { 'NOT HERE' }
$gr.DrawString($state,(Font 'Segoe UI' 6 'Bold'),$(if ($a.Here) { [Drawing.Brushes]::MediumAquamarine } else { $dim }),144,34)
$br.Dispose(); $dim.Dispose(); $fmt.Dispose()
})
$p.Add_Click({ param($s,$e) $a = $s.Tag; if ($a.Here) { $a.On = -not $a.On; $s.Invalidate(); Update-Count } })
$grid.Controls.Add($p)
}
function Update-Bloat {
$have = @(Get-AppxPackage | ForEach-Object { $_.Name })
foreach ($a in $bloat) { $a.Here = $have -contains $a.Id; $a.On = $a.Here -and $a.Rec }
$count.Text = "$(@($bloat | Where-Object { $_.Here }).Count) removable apps found. Pick what goes."
Show-Bloat
}
$rescan.Add_Click({ Update-Bloat })
$filter.Add_TextChanged({ Show-Bloat })
$recBtn.Add_Click({ foreach ($a in $bloat) { $a.On = $a.Here -and $a.Rec }; Show-Bloat })
$clearBtn.Add_Click({ foreach ($a in $bloat) { $a.On = $false }; Show-Bloat })
$remove.Add_Click({
$picked = @($bloat | Where-Object { $_.On })
if (-not (Ask "Remove these apps for your account? Undo My Changes will not bring them back.`n`n$(($picked | ForEach-Object { $_.Name }) -join ', ')")) { return }
$remove.Text = 'Removing...'; $form.Refresh()
$failed = @(foreach ($a in $picked) { try { Get-AppxPackage -Name $a.Id | Remove-AppxPackage -ErrorAction Stop } catch { $a.Name } })
Update-Bloat
$msg = if ($failed) { "Could not remove: $($failed -join ', ')" } else { 'Done. Removed apps can be reinstalled from Microsoft Store.' }
[void][Windows.Forms.MessageBox]::Show($msg,'Center Tweaks')
})
function Ease($t) { 1 - [math]::Pow(1 - [math]::Max(0,[math]::Min(1,$t)),3) }
function Set-Page($page) {
$form.SuspendLayout()
$isHome = $page -eq 'home'; $isNet = $page -eq 'internet'; $isList = -not ($isHome -or $isNet)
foreach ($c in @($heading,$active,$wrap,$scroll,$frame,$side)) { $c.Visible = $isList }
foreach ($c in @($homeHead,$coreCard,$historyCard,$statCard,$actionCard)) { $c.Visible = $isHome }
foreach ($c in $gauges.Values) { $c.Visible = -not $isNet }
$netPanel.Visible = $isNet; $pingPanel.Visible = $isNet
$n = 0
foreach ($b in $actions) {
$b.Visible = -not $isNet
if ($isHome) {
$b.SetBounds((714 + 182 * ($n % 2)), (494 + 50 * [math]::Floor($n / 2)), 176, 44); $b.Tag.Behind = $card
} else {
$b.SetBounds(12, (104 + 56 * $n), 186, 46); $b.Tag.Behind = $side.BackColor
}
$b.Invalidate(); $n++
}
$debloatPanel.Visible = $page -eq 'debloat'
if ($setPanel) { $setPanel.Visible = $page -eq 'settings'; $setPanel.BringToFront() }
if ($tw) { $tw.Visible = $page -eq 'pc'; if ($tw.Visible) { $tw.BringToFront(); Show-Grid } }
if ($debloatPanel.Visible) { Update-Bloat; $debloatPanel.BringToFront() }
$form.ResumeLayout()
}
function New-Ghost {
$size = $body.Size; $at = $body.PointToScreen((New-Object Drawing.Point(0,64)))
$bmp = New-Object Drawing.Bitmap($size.Width, ($size.Height - 64))
$g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($at, [Drawing.Point]::Empty, $bmp.Size); $g.Dispose()
$o = New-Object Windows.Forms.Form
$o.FormBorderStyle = 'None'; $o.ShowInTaskbar = $false; $o.StartPosition = 'Manual'; $o.AutoScaleMode = 'None'
$o.BackColor = $black; $o.BackgroundImage = $bmp; $o.Location = $at; $o.Opacity = 0
$o.Show($form); $o.Size = $bmp.Size; $o.Refresh(); $o.Opacity = $form.Opacity; $o
}
function Hide-Ghost($o) {
$form.Refresh()
$from = $o.Opacity; $sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.ElapsedMilliseconds -lt 450) {
$o.Opacity = $from * (1 - $sw.ElapsedMilliseconds / 450)
[Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10
}
$img = $o.BackgroundImage; $o.Close(); $o.Dispose(); $img.Dispose(); $form.Activate()
}
function Show-Tab($tab,$name) {
if ($script:busy) { return }
$script:busy = $true; $timer.Stop()
$ghost = if ($script:fadeReady -and $script:tabName -ne $name) { New-Ghost }
$script:fadeReady = $true
$script:tab = $tab; $script:tabName = $name
if ($find.Text) { $script:clearing = $true; $find.Text = ''; $script:clearing = $false }
$heading.Text = T $name; $script:selected = $name
Set-Page $tab
foreach ($h in $hovers) { $h.Invalidate() }
$list.AutoScrollPosition = New-Object Drawing.Point(0,0)
$shown = @()
foreach ($c in $cards) {
$box = $c.Button.Parent; $box.Visible = $false
if ($c.Tab -eq $tab) { $box.Location = New-Object Drawing.Point(-460,($shown.Count * 83)); $shown += $box }
}
Update-Cards
foreach ($box in $shown) { $box.Left = 0; $box.Visible = $true }
if ($ghost) { Hide-Ghost $ghost }
$timer.Start(); $script:busy = $false
}
function Fade($f,$from,$to,$ms) {
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.ElapsedMilliseconds -lt $ms) {
$f.Opacity = $from + ($to - $from) * (Ease ($sw.ElapsedMilliseconds / $ms))
[Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10
}
$f.Opacity = $to
}
try {
Add-Type -Namespace Win -Name Fx -MemberDefinition '[DllImport("winmm.dll")] public static extern int timeBeginPeriod(int ms); [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);'
[void][Win.Fx]::timeBeginPeriod(1)
} catch {}
function Set-Smooth($c) {
try { $c.GetType().GetProperty('DoubleBuffered',[Reflection.BindingFlags]'Instance,NonPublic').SetValue($c,$true,$null) } catch {}
foreach ($k in $c.Controls) { Set-Smooth $k }
}
function Animate($ms,$step) {
$sw = [Diagnostics.Stopwatch]::StartNew()
do {
$k = [math]::Min(1, $sw.ElapsedMilliseconds / $ms)
& $step $k
$sp.Invalidate(); $sp.Update(); [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 1
} while ($k -lt 1)
}
function Show-Splash {
$sp = New-Object Windows.Forms.Form
$sp.FormBorderStyle = 'None'; $sp.StartPosition = 'CenterScreen'; $sp.TopMost = $true; $sp.ShowInTaskbar = $false
$sp.ClientSize = New-Object Drawing.Size(460,220); $sp.BackColor = $black; $sp.Opacity = 0
try { $r = 2; [void][Win.Fx]::DwmSetWindowAttribute($sp.Handle,33,[ref]$r,4) } catch {}
Set-Smooth $sp
$script:textIn = 0; $script:fill = 0
$sp.Add_Paint({
param($sender,$e)
$gr = $e.Graphics; $gr.SmoothingMode = 'AntiAlias'; $gr.PixelOffsetMode = 'HighQuality'; $gr.TextRenderingHint = 'AntiAlias'
$a = [int](255 * $script:textIn)
$br = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($a,139,41,219))
$sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
$gr.DrawString('CT TWEAKS',(Font 'Segoe UI' 36 'Bold'),$br,(New-Object Drawing.RectangleF(0,(62 - 16 * $script:textIn),460,90)),$sf)
$pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int]($a / 4),139,41,219),5)
$pen.StartCap = 'Round'; $pen.EndCap = 'Round'
$gr.DrawLine($pen,80,162,380,162)
if ($script:fill -gt 0) { $pen.Color = $br.Color; $gr.DrawLine($pen,80,162,[single](80 + 300 * $script:fill),162) }
$br.Dispose(); $pen.Dispose()
})
$sp.Show()
Animate 900 { param($k) $sp.Opacity = 0.96 * (Ease $k) }
Animate 700 { param($k) $script:textIn = Ease $k }
Animate 1800 { param($k) $script:fill = $k * $k * $k * ($k * ($k * 6 - 15) + 10) }
Animate 1000 { param($k) $sp.Opacity = 0.96 * (1 - (Ease $k)) }
$sp.Close(); $sp.Dispose()
}
function Leave-Home { if ($script:selected -eq 'Home') { Show-Tab 'pc' 'Optimize' } }
$items = @(
@('Home', { Show-Tab 'home' 'Home' }),
@('Optimize', { Show-Tab 'pc' 'Optimize' }),
@('Network', { Show-Tab 'net' 'Network' }),
@('Internet', { Show-Tab 'internet' 'Internet' }),
@('Mouse', { Show-Tab 'mouse' 'Mouse' }),
@('Tools', { Show-Tab 'tools' 'Tools' }),
@('Debloat', { Show-Tab 'debloat' 'Debloat' }),
@('Settings', { Show-Tab 'settings' 'Settings' }),
@('Restore Point', { Leave-Home; New-RestorePoint }),
@('CPU Usage by App', { Leave-Home; Show-Hogs }),
@('Background Apps', { Leave-Home; Close-Background }),
@('RAM Cleaner', { Leave-Home; Clear-Ram }),
@('Speed Checklist', { Leave-Home; Show-Checklist }),
@('Undo My Changes', { Leave-Home; Undo-All; Update-Cards })
)
$tabWidths = @{'Home'=88; 'Optimize'=114; 'Network'=110; 'Internet'=108; 'Mouse'=100; 'Tools'=106; 'Debloat'=110; 'Settings'=128}
$actions = New-Object Collections.ArrayList
$tabX = 142
foreach ($i in $items) {
$b = Add-Control Button 12 104 186 46
$b.Text = $i[0]; $b.FlatStyle = 'Flat'; $b.Cursor = 'Hand'
$b.FlatAppearance.BorderSize = 0
$isTab = $tabWidths.ContainsKey($i[0])
$b.Font = Font 'Segoe UI' 9
Set-Round $b $card $black
$b.Tag.Hot = RGB 127 38 200; $b.Tag.Tab = $isTab
if ($isTab) { $b.SetBounds($tabX,13,$tabWidths[$i[0]],38); $tabX += $tabWidths[$i[0]] + 5 }
else { [void]$actions.Add($b) }
$b.Add_Click($i[1]); $b.BringToFront()
}
$searchBar.BringToFront()
$side.SetBounds(0,64,210,596); $side.Text = 'QUICK ACTIONS'; $side.TextAlign = 'TopCenter'; $side.Padding = New-Object Windows.Forms.Padding(0,14,0,0)
$side.ForeColor = RGB 176 154 195
$side.SendToBack()
$wrap = Add-Control Panel 226 150 444 494
$wrap.Controls.Add($list)
$list.SetBounds(0,0,(444 + [Windows.Forms.SystemInformation]::VerticalScrollBarWidth),494)
$scroll = Add-Control Panel 678 150 10 494
$scroll.BackColor = $black
$scroll.Cursor = 'Hand'
$scroll.Add_Paint({
param($sender,$e)
Draw-Round $e.Graphics 10 $sender.Height (RGB 24 14 32) 8
$total = $list.DisplayRectangle.Height; $view = $list.ClientSize.Height
if ($total -le $view) { return }
$h = [int][math]::Max(40, $sender.Height * $view / $total)
$top = [int](($sender.Height - $h) * (-$list.DisplayRectangle.Y) / ($total - $view))
$e.Graphics.TranslateTransform(0,$top)
Draw-Round $e.Graphics 10 $h (RGB 139 41 219) 8
})
$drag = {
param($sender,$e)
if ($e.Button -ne 'Left') { return }
$max = $list.DisplayRectangle.Height - $list.ClientSize.Height
if ($max -le 0) { return }
$pos = [int]($max * [math]::Max(0,[math]::Min(1, $e.Y / $sender.Height)))
$list.AutoScrollPosition = New-Object Drawing.Point(0,$pos)
$sender.Invalidate()
}
$scroll.Add_MouseDown($drag); $scroll.Add_MouseMove($drag)
$watch = New-Object Windows.Forms.Timer; $watch.Interval = 40
$watch.Add_Tick({
$now = "$($list.DisplayRectangle.Y) $($list.DisplayRectangle.Height)"
if ($now -ne $script:last) { $script:last = $now; $scroll.Invalidate() }
})
$watch.Start()
Log 'Welcome. Start with "Restore Point".'
$hoverTimer = New-Object Windows.Forms.Timer; $hoverTimer.Interval = 16
$hoverTimer.Add_Tick({
$mouse = [Windows.Forms.Cursor]::Position
foreach ($c in $hovers) {
if (-not $c.Visible) { continue }
$isCard = $c -is [Windows.Forms.Panel]
$old = if ($isCard) { $c.Tag } else { $c.Tag.K }
$inside = $c.ClientRectangle.Contains($c.PointToClient($mouse))
if ($isCard -and $inside) { $inside = $wrap.ClientRectangle.Contains($wrap.PointToClient($mouse)) }
$new = if ($inside) { [math]::Min(1, $old + 0.12) } else { [math]::Max(0, $old - 0.09) }
if ($new -eq $old) { continue }
if ($isCard) {
$c.Tag = $new; $fill = Mix $card (RGB 120 36 189) $new
foreach ($k in $c.Controls) {
if ($k -is [Windows.Forms.Button]) { $k.Tag.Behind = $fill } else { $k.BackColor = $fill }
if ($k -is [Windows.Forms.Label] -and $k.Top -gt 30) { $k.ForeColor = Mix $grey $white $new }
$k.Invalidate()
}
} else { $c.Tag.K = $new }
$c.Invalidate()
}
})
$hoverTimer.Start()
$body = New-Object Windows.Forms.Panel; $body.SetBounds(0,0,1100,660)
foreach ($k in @($form.Controls)) { $body.Controls.Add($k) }
$form.Controls.Add($body)
$tw = New-Object Windows.Forms.Panel; $tw.SetBounds(0,64,1100,596); $tw.BackColor = $black; $tw.Visible = $false; $body.Controls.Add($tw)
function New-Lbl($p,$x,$y,$w,$h,$text,$size,$color) { $l = New-Object Windows.Forms.Label; $l.SetBounds($x,$y,$w,$h); $l.Text = $text; $l.Font = Font 'Segoe UI' $size; $l.ForeColor = $color; $p.Controls.Add($l); $l }
function New-Btn($p,$x,$y,$w,$h,$text,$fill) { $b = New-Object Windows.Forms.Button; $b.SetBounds($x,$y,$w,$h); $b.Text = $text; $b.Font = Font 'Segoe UI' 9; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.BackColor = $fill; $b.ForeColor = $white; $b.Cursor = 'Hand'; $p.Controls.Add($b)
$b.Add_Paint({ param($s,$e)
$e.Graphics.Clear($s.Parent.BackColor)
Draw-Round $e.Graphics $s.Width $s.Height $s.BackColor 14
[Windows.Forms.TextRenderer]::DrawText($e.Graphics,(T $s.Text),$s.Font,$s.ClientRectangle,$s.ForeColor,[Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter')
}); $b }
$null = New-Lbl $tw 16 4 300 32 'Tweaks' 16 $white
$null = New-Lbl $tw 18 38 600 20 'Flip a switch to apply. Flip it back to undo. Your original settings are saved.' 9 $grey
$find = New-Object Windows.Forms.TextBox; $find.SetBounds(804,14,276,26); $find.BackColor = $card; $find.ForeColor = $white; $find.BorderStyle = 'FixedSingle'; $find.Font = Font 'Segoe UI' 10; $findBox = New-Object Windows.Forms.Panel; $findBox.SetBounds(804,12,276,32); $tw.Controls.Add($findBox)
$findBox.Add_Paint({ param($s,$e) Draw-Round $e.Graphics $s.Width $s.Height $card 14 })
$find.BorderStyle = 'None'; $find.SetBounds(10,7,256,20); $findBox.Controls.Add($find)
$searchBar = $find
$null = New-Lbl $tw 730 18 70 20 'Search:' 9 $grey
$applyAll = New-Btn $tw 772 62 180 34 'Apply recommended' (RGB 139 41 219)
$undoAll = New-Btn $tw 962 62 118 34 'Undo all' $card
$status = New-Lbl $tw 18 102 1060 20 '' 9 (RGB 190 130 255)
$area = New-Object Windows.Forms.Panel; $area.SetBounds(16,126,1068,462); $area.AutoScroll = $true; $tw.Controls.Add($area)
$extra = @(
@{Title='High priority for games'; Cat='Gaming'; Id='gamepriority'; Why='Tells the Windows scheduler to give games high CPU, GPU and disk priority. Turn it on so background work is less likely to cause stutter.'},
@{Title='Disable power throttling'; Cat='CPU'; Id='powerthrottle'; Why='Stops Windows slowing programs down to save power, so they run at full speed. Uses more battery on laptops.'},
@{Title='Prioritize the active game'; Cat='CPU'; Id='priority'; Why='Gives the window you are using more CPU time than background programs. Good for steadier frame times.'},
@{Title='Lower priority for Epic launcher'; Cat='Gaming'; Id='epic'; Why='Runs the Epic launcher and its web helper below normal priority, so they take less CPU from Fortnite. Restart the launcher.'},
@{Title='Hardware-accelerated GPU scheduling'; Cat='Graphics'; Id='hags'; Why='Lets the graphics card manage its own memory, which can cut input delay. Needs GTX 1000 / RX 5000 or newer. Turn off if games stutter.'},
@{Title='Optimizations for windowed games'; Cat='Graphics'; Id='windowed'; Why='Borderless and windowed games use the faster display path, for less input delay. Windows 11 setting.'},
@{Title='Disable multiplane overlay'; Cat='Graphics'; Id='mpo'; Why='Can fix flickering, black screens or stutter in borderless games on some PCs. Turn on only if you see those.'})
foreach ($x in $extra) {
$x.On = [scriptblock]::Create("Has 'tw_$($x.Id).json'"); $x.Do = [scriptblock]::Create("Tweak '$($x.Id)'")
}
$gridCards = @($extra) + @($cards | Where-Object { $_.Tab -eq 'pc' })
$rec = 'High priority for games','Disable power throttling','Prioritize the active game','Lower priority for Epic launcher','Optimizations for windowed games','Game Mode + Recording Off','Game Scheduling Priority','Remove Startup App Delay'
$medium = 'Hardware-accelerated GPU scheduling','Disable multiplane overlay','Kernel Memory Mitigations','Search Indexing + SysMain Off','Windows Update Blocker','Keep All CPU Cores Active'
$reboot = 'Hardware-accelerated GPU scheduling','Disable multiplane overlay','Disable power throttling','Kernel Memory Mitigations','Search Indexing + SysMain Off','Process Count Reduction',"Disable Nagle's Algorithm",'Disable LLMNR Broadcasts'
foreach ($c in $gridCards) {
if (-not $c.Cat) {
$c.Cat = if ($c.Title -match 'NVIDIA|Frames|Threaded|Texture|Animation|Transparency') { 'Graphics' } elseif ($c.Title -match 'Game|Update Blocker|DO Solo|Edge') { 'Gaming' } else { 'CPU' }
}
$p = New-Object Windows.Forms.Panel; $p.Size = New-Object Drawing.Size(340,172); $p.BackColor = $black; $p.Tag = $c; $c.Box = $p; $area.Controls.Add($p)
$p.Add_Paint({
param($s,$e)
$c = $s.Tag; $g = $e.Graphics; $g.TextRenderingHint = 'AntiAliasGridFit'
Draw-Round $g $s.Width $s.Height (RGB 57 34 76); $g.TranslateTransform(1,1); Draw-Round $g 338 170 $card; $g.ResetTransform()
$on = $c.On -and (& $c.On)
$sf = New-Object Drawing.StringFormat; $sf.Trimming = 'EllipsisCharacter'
$g.DrawString($c.Title,(Font 'Segoe UI' 10),[Drawing.Brushes]::White,(New-Object Drawing.RectangleF(12,10,266,20)),$sf)
if ($on) { $g.DrawString('Active',(Font 'Segoe UI' 8),[Drawing.Brushes]::MediumSpringGreen,284,12) }
$why = if ($c.WhyLabel) { $c.WhyLabel.Text } else { $c.Why }
$g.DrawString($why,(Font 'Segoe UI' 8.5),[Drawing.Brushes]::Thistle,(New-Object Drawing.RectangleF(12,36,316,92)),$sf)
$tags = @(); if ($rec -contains $c.Title) { $tags += 'Recommended' }
$tags += if ($medium -contains $c.Title) { 'Medium risk' } else { 'Low risk' }
if ($reboot -contains $c.Title) { $tags += 'Restart' }
$x = 12
foreach ($t in $tags) {
$br = if ($t -eq 'Medium risk') { [Drawing.Brushes]::Orange } elseif ($t -eq 'Low risk') { [Drawing.Brushes]::MediumSpringGreen } else { [Drawing.Brushes]::Violet }
$g.DrawString($t,(Font 'Segoe UI' 8),$br,$x,142); $x += [int]$g.MeasureString($t,(Font 'Segoe UI' 8)).Width + 8
}
$g.SmoothingMode = 'AntiAlias'
if ($c.On) {
$br = New-Object Drawing.SolidBrush($(if ($on) { RGB 139 41 219 } else { RGB 78 62 90 }))
$g.FillEllipse($br,274,137,26,26); $g.FillEllipse($br,300,137,26,26); $g.FillRectangle($br,287,137,26,26); $br.Dispose()
$g.FillEllipse([Drawing.Brushes]::White,$(if ($on) { 303 } else { 277 }),140,20,20)
} else { $g.DrawString($(if ($c.Label) { $c.Label } else { 'OPEN' }),(Font 'Segoe UI' 9),[Drawing.Brushes]::White,276,141) }
$sf.Dispose()
})
$p.Cursor = 'Hand'
$p.Add_MouseClick({ param($s,$e) if ($e.X -ge 268 -and $e.Y -ge 130) { Invoke-Card $s.Tag } })
}
$bar = New-Object Windows.Forms.Panel; $bar.SetBounds(12,8,520,40); $bar.BackColor = RGB 62 44 14; $bar.Visible = $false; $form.Controls.Add($bar)
$barText = New-Lbl $bar 12 10 290 22 '' 9.5 (RGB 255 200 80)
$now = New-Btn $bar 310 5 112 30 'Restart now' (RGB 139 41 219)
$later = New-Btn $bar 430 5 80 30 'Later' (RGB 24 14 32)
$boot = try { [string](Get-CimInstance Win32_OperatingSystem).LastBootUpTime.Ticks } catch { '' }
$restartFile = Join-Path $dir 'restart.txt'
$saved = @(Get-Content $restartFile -ErrorAction SilentlyContinue)
$pending = New-Object Collections.ArrayList
if ($saved.Count -gt 1 -and $saved[0] -eq $boot) { foreach ($n in $saved[1..($saved.Count-1)]) { [void]$pending.Add($n) } }
function Set-Bar($show) {
$bar.Visible = $show
$body.Top = if ($show) { 56 } else { 0 }
$form.ClientSize = New-Object Drawing.Size(1100,$(if ($show) { 716 } else { 660 }))
}
function Show-Pending {
$n = $pending.Count
$barText.Text = if ($n -eq 1) { '1 change needs a restart to finish' } else { "$n changes need a restart to finish" }
Set-Bar ($n -gt 0)
}
function Note-Change($title) {
if ($reboot -notcontains $title) { return }
if ($pending.Contains($title)) { $pending.Remove($title) } else { [void]$pending.Add($title) }
Set-Content $restartFile (@($boot) + @($pending))
Show-Pending
}
$later.Add_Click({ Set-Bar $false })
$now.Add_Click({ if (Ask "Restart your PC now?`nSave your work first.") { Start-Process shutdown.exe '/r /t 0' -WindowStyle Hidden } })
function Invoke-Card($c) {
if ($script:working) { return }
$script:working = $true
try {
$was = $c.On -and (& $c.On)
& $c.Do
Update-Cards
if ($c.On) {
$is = & $c.On
if ($was -ne $is) { Note-Change $c.Title }
$status.Text = if ($was -ne $is) { "$($c.Title): $(if ($is) { 'applied' } else { 'turned off' })." } else { "$($c.Title): $(@($out.Lines | Where-Object { $_ })[-1])" }
}
} finally { $script:working = $false; $area.Invalidate($true) }
}
function Show-Grid {
$area.SuspendLayout(); $area.AutoScrollPosition = New-Object Drawing.Point(0,0)
foreach ($h in @($area.Controls | Where-Object { $_ -is [Windows.Forms.Label] })) { $area.Controls.Remove($h); $h.Dispose() }
$names = @{CPU='CPU & PERFORMANCE'; Gaming='GAMING'; Graphics='GRAPHICS'}
$ys = @(26,26,26); $i = 0
foreach ($c in $gridCards) { $c.Box.Visible = $false }
foreach ($cat in 'CPU','Gaming','Graphics') {
$shown = @($gridCards | Where-Object { $_.Cat -eq $cat -and ($script:cat -eq 'All' -or $script:cat -eq $cat) -and $_.Title.ToLower().Contains($find.Text.ToLower()) })
if ($script:cat -eq 'All') {
$col = @{CPU=0; Gaming=1; Graphics=2}[$cat]
$null = New-Lbl $area (350 * $col + 2) 2 300 20 $names[$cat] 8.5 $grey
}
foreach ($c in $shown) {
if ($script:cat -ne 'All') { $col = $i % 3; $i++ }
$c.Box.Location = New-Object Drawing.Point((350 * $col),$ys[$col]); $ys[$col] += 180; $c.Box.Visible = $true
}
}
$area.ResumeLayout()
}
$script:cat = 'All'; $x = 16; $chips = @()
foreach ($n in 'All','CPU','Gaming','Graphics') {
$b = New-Btn $tw $x 62 92 34 $n $(if ($n -eq 'All') { RGB 139 41 219 } else { $card })
$chips += $b; $x += 100
$b.Add_Click({ param($s,$e) $script:cat = $s.Text; foreach ($k in $chips) { $k.BackColor = if ($k -eq $s) { RGB 139 41 219 } else { $card } }; Show-Grid })
}
$find.Add_TextChanged({ if (-not $script:clearing) { Show-Grid } })
$applyAll.Add_Click({
$todo = @($gridCards | Where-Object { $rec -contains $_.Title -and -not (& $_.On) })
if (-not $todo) { $status.Text = 'All recommended tweaks are already on.'; return }
$applyAll.Enabled = $false; $i = 0
foreach ($c in $todo) { $i++; $status.Text = "Applying $i of $($todo.Count): $($c.Title)"; $form.Refresh(); Invoke-Card $c }
$applyAll.Enabled = $true; $status.Text = "Finished. $(@($todo | Where-Object { & $_.On }).Count) of $($todo.Count) recommended tweaks applied."
})
$undoAll.Add_Click({
if (-not (Ask 'Undo all the changes Center Tweaks made?')) { return }
$was = @($gridCards | Where-Object { $_.On -and (& $_.On) })
Undo-All; Update-Cards
foreach ($c in $was) { if (-not (& $c.On)) { Note-Change $c.Title } }
$status.Text = 'Undo finished.'; $area.Invalidate($true)
})
Show-Grid
if ($pending.Count) { Show-Pending }
$setPanel = New-Object Windows.Forms.Panel; $setPanel.SetBounds(0,64,1100,596); $setPanel.BackColor = $black; $setPanel.Visible = $false; $body.Controls.Add($setPanel)
$orig = @{}
function Set-Language {
$queue = New-Object Collections.Queue; $queue.Enqueue($form)
while ($queue.Count) {
$c = $queue.Dequeue(); foreach ($k in $c.Controls) { $queue.Enqueue($k) }
if ($c -is [Windows.Forms.Label] -and $c -ne $heading) {
if (-not $orig.ContainsKey($c)) { $orig[$c] = $c.Text }
if ($words.ContainsKey($orig[$c])) { $c.Text = T $orig[$c] }
}
}
$heading.Text = T $script:selected
$form.Invalidate($true)
}
function Save-Cfg { $cfg | ConvertTo-Json | Set-Content $setFile }
$null = New-Lbl $setPanel 40 20 500 36 'Settings' 18 $white
$null = New-Lbl $setPanel 40 76 300 24 'Language' 11 $white
$x = 40
foreach ($l in @(@('en','English'),@('sv','Svenska'),@('de','Deutsch'),@('fr',"Fran$([char]0xE7)ais"))) {
$b = New-Btn $setPanel $x 106 130 38 $l[1] $(if ($cfg.lang -eq $l[0]) { RGB 139 41 219 } else { $card })
$b.Name = $l[0]; $x += 140
$b.Add_Click({ param($s,$e)
$cfg.lang = $s.Name; Save-Cfg
foreach ($k in $setPanel.Controls) { if ($k.Name.Length -eq 2) { $k.BackColor = if ($k -eq $s) { RGB 139 41 219 } else { $card } } }
Set-Language })
}
$y = 170
foreach ($o in @(@('updates','Check for updates at startup'),@('intro','Intro animation'),@('glass','See-through window'))) {
$null = New-Lbl $setPanel 40 ($y + 8) 340 24 $o[1] 10 $white
$b = New-Btn $setPanel 400 $y 90 36 $(if ($cfg[$o[0]]) { 'ON' } else { 'OFF' }) $(if ($cfg[$o[0]]) { RGB 139 41 219 } else { $card })
$b.Tag = $o[0]
$b.Add_Click({ param($s,$e)
$id = $s.Tag; $cfg[$id] = -not $cfg[$id]; Save-Cfg
$s.Text = if ($cfg[$id]) { 'ON' } else { 'OFF' }; $s.BackColor = if ($cfg[$id]) { RGB 139 41 219 } else { $card }
if ($id -eq 'glass') { $form.Opacity = if ($cfg.glass) { 0.92 } else { 1 } } })
$y += 48
}
$b = New-Btn $setPanel 40 340 220 40 'Restore Point' $card; $b.Add_Click({ New-RestorePoint })
$b = New-Btn $setPanel 270 340 220 40 'Open backup folder' $card; $b.Add_Click({ Start-Process explorer.exe "`"$dir`"" })
$b = New-Btn $setPanel 500 340 220 40 'Undo all' $card; $b.Add_Click({ if (Ask 'Undo all the changes Center Tweaks made?') { Undo-All; Update-Cards } })
$null = New-Lbl $setPanel 40 400 400 24 "Center Tweaks v$appVersion" 9 $grey
Set-Language
Get-ChildItem $dir -Filter tw_*.json | Where-Object { (Get-Content $_.FullName -Raw) -notmatch '"P":\s*"HKEY_' } | Remove-Item
Set-Smooth $form
$timer.Start()
if ($cfg.intro) { Show-Splash }
$form.Opacity = 0
$form.Add_Shown({ $form.Activate(); Show-Tab 'home' 'Home'; Set-Smooth $form; $form.Refresh(); [Windows.Forms.Application]::DoEvents(); $sw = [Diagnostics.Stopwatch]::StartNew(); do { $k = [math]::Min(1, $sw.ElapsedMilliseconds / 2400); $form.Opacity = $(if ($cfg.glass) { 0.92 } else { 1 }) * $k * $k * (3 - 2 * $k); [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 1 } while ($k -lt 1) })
$iconData = [Convert]::FromBase64String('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')
$form.Icon = New-Object Drawing.Icon((New-Object IO.MemoryStream(,$iconData)))
try {
Add-Type -Namespace Dwm -Name Api -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);'
foreach ($pair in @(@(20,1), @(35,0x000C0604), @(36,0x00DB298B), @(34,0x00DB298B))) {
$value = [int]$pair[1]
[void][Dwm.Api]::DwmSetWindowAttribute($form.Handle, $pair[0], [ref]$value, 4)
}
} catch {}
[void]$form.ShowDialog()
$timer.Stop()
try { $sampler.Stop(); $sampler.Dispose() } catch {}
\
                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       