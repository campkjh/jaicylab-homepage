# 윈도우 러너에서 프로그램을 진짜로 켜 보고 찍는다 — 가짜 서버(mock.mjs) + 개발판(--script)으로 한 바퀴, 그다음 배포용 설치 파일을 깔고 · 켜고 · 지운다.
# 결과는 전부 $Out 에. 어느 하나가 안 돼도 끝까지 간다.
param([string]$Out)
$ErrorActionPreference = 'Continue'
$win = (Resolve-Path "$PSScriptRoot/..").Path
$tmp = "$env:RUNNER_TEMP/jl"; $pub = "$tmp/download"
New-Item -ItemType Directory -Force $Out, $pub | Out-Null
$note = "$Out/result.txt"
function Say($t) { $l = "$(Get-Date -Format HH:mm:ss) $t"; Write-Host $l; Add-Content -Path $note -Value $l -Encoding utf8 }
function Check($what, $ok) { Say ("{0} {1}" -f $(if ($ok) { '[됨]' } else { '[안 됨]' }), $what) }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type 'using System; using System.Runtime.InteropServices; public static class Sys { [DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(uint action, int p, IntPtr v, uint f); }'
function Shot($n) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = New-Object System.Drawing.Bitmap $b.Width, $b.Height; $g = [System.Drawing.Graphics]::FromImage($i)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size); $i.Save("$Out/$n.png"); $g.Dispose(); $i.Dispose()
}
powershell -NoProfile -Command 'Set-DisplayResolution -Width 1600 -Height 1000 -Force' 2>&1 | Out-Null
powershell -NoProfile -Command 'Set-DisplayResolution -Width 1920 -Height 1080 -Force' 2>&1 | Out-Null
# 보통 PC 처럼 글자 다듬기를 켠다 — 러너는 꺼져 있다
[Sys]::SystemParametersInfo(0x4B, 1, [IntPtr]::Zero, 3) | Out-Null; [Sys]::SystemParametersInfo(0x200B, 0, [IntPtr]2, 3) | Out-Null
function Zoom($i) { Say "배율 $i → $([Sys]::SystemParametersInfo(0x9F, $i, [IntPtr]::Zero, 1))"; Start-Sleep 3 }
Set-TimeZone 'Korea Standard Time' -ErrorAction SilentlyContinue
Say "화면 $([System.Windows.Forms.Screen]::PrimaryScreen.Bounds) · $((Get-CimInstance Win32_OperatingSystem).Caption)"
function Alive { @(Get-Process JaicyLab -ErrorAction SilentlyContinue).Count }

$setup = Get-ChildItem $Out -Filter 'JaicyLab-windows-*.exe' | Select-Object -First 1
$ver = (Get-Content "$win/version.txt").Trim()
if ($setup) { Copy-Item $setup.FullName "$pub/test-update.exe" }
function Release($v, $sha) { @{ windows = @{ version = $v; url = '/download/test-update.exe'; sha256 = $sha; size = $setup.Length } } | ConvertTo-Json | Set-Content "$pub/version.json" -Encoding utf8 }
if ($setup) { Release $ver ('0' * 64) }
$port = 47931
$mock = Start-Process node -ArgumentList "`"$win/dev/mock.mjs`"", $port, "`"$tmp`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/mock.txt" -RedirectStandardError "$Out/mock-err.txt"
Start-Sleep 2

# ── 배포판에 시험 통로가 없는지 ──
foreach ($f in "$win/bin/Release/net48/JaicyLab.exe") {
  if (Test-Path $f) {
    $b = [IO.File]::ReadAllBytes($f); $t = [Text.Encoding]::Unicode.GetString($b) + [Text.Encoding]::Unicode.GetString($b, 1, $b.Length - 1) + [Text.Encoding]::ASCII.GetString($b)
    foreach ($w in 'localhost', '127.0.0.1', 'JL_ORIGIN', 'JL_HOME', '--script', 'SetCursorPos') { Check "배포판에 '$w' 없음" (-not $t.Contains($w)) }
    Check '배포판 주소는 jaicylab.com' ($t.Contains('https://jaicylab.com'))
  }
}

# ── 개발판으로 한 바퀴 ──
$exe = "$win/bin/Debug/net48/JaicyLab.exe"
$env:JL_ORIGIN = "http://127.0.0.1:$port"
function Tour($name, $home2, [int]$sec = 300) {
  $env:JL_HOME = "$tmp/$home2"; New-Item -ItemType Directory -Force $env:JL_HOME | Out-Null
  $text = [IO.File]::ReadAllText("$win/dev/$name.txt").Replace('{TMP}', $tmp.Replace('/', '\')).Replace('{OUT}', $Out.Replace('/', '\'))
  [IO.File]::WriteAllText("$tmp/$name.txt", $text)
  Add-Content "$Out/log.txt" "── $name" -Encoding utf8
  $p = Start-Process $exe -ArgumentList '--script', "`"$tmp/$name.txt`"", '--out', "`"$Out`"" -PassThru; $null = $p.Handle
  if (-not $p.WaitForExit($sec * 1000)) { Shot "stuck-$name"; $p | Stop-Process -Force; Check "$name 끝까지" $false } else { Check "$name (안 된 것 $($p.ExitCode))" ($p.ExitCode -eq 0) }
  if (Test-Path "$env:JL_HOME/error.txt") { Add-Content "$Out/errors.txt" "── $name" -Encoding utf8; Get-Content "$env:JL_HOME/error.txt" -Encoding utf8 | Add-Content "$Out/errors.txt" -Encoding utf8; Remove-Item "$env:JL_HOME/error.txt" }
}
if (Test-Path $exe) {
  foreach ($t in Get-ChildItem "$win/dev" -Filter '1*.txt' | Sort-Object Name) { Tour $t.BaseName 'staff' }
  foreach ($t in Get-ChildItem "$win/dev" -Filter '2*.txt' | Sort-Object Name) { Tour $t.BaseName 'partner' }
  # 로그인 정보가 글자로 남지 않는지(DPAPI)
  $raw = Get-ChildItem "$tmp/staff" -Recurse -File | ForEach-Object { [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($_.FullName)) }
  Check '저장한 로그인은 암호화됨' (-not (($raw -join '') -match 'sample-staff'))
  # 150% 화면
  if (Test-Path "$win/dev/3zoom.txt") { Zoom 2; Tour '3zoom' 'staff'; Zoom 0 }
  # 새 버전
  if ($setup) {
    $env:JL_HOME = "$tmp/staff"
    Release '9.9.8' ('0' * 64); Tour '4badsha' 'staff'
    Release '9.9.9' (Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower(); Tour '5update' 'staff' 60
    Start-Sleep 25; $p = Get-Process JaicyLab -ErrorAction SilentlyContinue; Shot '90-updated'
    Check "업데이트 뒤 깔린 프로그램이 켜짐: $($p.Path -join ', ')" ("$($p.Path)" -match 'Programs')
    Get-Process JaicyLab -ErrorAction SilentlyContinue | Stop-Process -Force
    $un = Get-ChildItem "$env:LOCALAPPDATA/Programs/JaicyLab" -Filter 'unins*.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($un) { Start-Process $un.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES'; Start-Sleep 10 }
  }
  # 여러 판에 걸쳐 서버로 간 말(지어낸 값)
  Copy-Item "$tmp/calls.txt" "$Out/calls.txt" -ErrorAction SilentlyContinue
} else { Check '개발판 빌드' $false }
$env:JL_ORIGIN = $null; $env:JL_HOME = $null

# ── 배포용 설치 파일 ──
function Run-Setup($file, [string[]]$a) { $p = Start-Process $file -ArgumentList $a -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(120000)) { Say '설치가 안 끝남'; return -1 }; return $p.ExitCode }
if ($setup) {
  Start-Process $setup.FullName; Start-Sleep 5; Shot '91-setup'
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 10; Shot '92-setup-done'
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 9; Shot '93-setup-opened'
  Check '설치 화면을 눌러 깔기 → 저절로 켜짐' ((Alive) -eq 1)
  $app = "$env:LOCALAPPDATA/Programs/JaicyLab"
  Start-Process "$app/JaicyLab.exe"; Start-Sleep 4; Check '하나만 실행' ((Alive) -eq 1)
  $quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
  $code = Run-Setup $setup.FullName $quiet; Start-Sleep 8
  Check "켜진 채 덮어 깔기(끝 $code)" ($code -eq 0 -and (Alive) -eq 1)
  Say ((Get-ChildItem $app -Recurse -File | ForEach-Object { "$($_.Name) $($_.Length)" }) -join ' · ')
  Say "바로 가기: $((Get-ChildItem "$env:APPDATA/Microsoft/Windows/Start Menu/Programs", ([Environment]::GetFolderPath('Desktop')) -Filter *.lnk -ErrorAction SilentlyContinue).Name -join ', ')"
  Check '저장 폴더가 생김' (Test-Path "$env:LOCALAPPDATA/JaicyLab/Desk")
  $un = Get-ChildItem $app -Filter 'unins*.exe' | Select-Object -First 1
  $null = Run-Setup $un.FullName ('/VERYSILENT', '/SUPPRESSMSGBOXES'); Start-Sleep 8
  Check '지우기(프로그램 · 저장한 것)' (-not (Test-Path "$app/JaicyLab.exe") -and -not (Test-Path "$env:LOCALAPPDATA/JaicyLab/Desk") -and (Alive) -eq 0)
  Say "설치 파일 $($setup.Name) $($setup.Length) $((Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower())"
} else { Check '설치 파일' $false }
Stop-Process -Id $mock.Id -Force -ErrorAction SilentlyContinue
Say '끝'
