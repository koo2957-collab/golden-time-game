# 빠른 테스트 (작업 중에 쓰는 것, 2026-11-30 사용자 결정)
#   지금 고치고 있는 폴더 그대로(커밋 전 변경 포함) 돌린다. 전체 테스트(test_bg.ps1)는 하루 1번, 푸시 전에만.
#   느린 파일(지난 전체 테스트에서 -SlowSec 초 이상 걸린 것)은 빼고, 여러 묶음으로 동시에 돌린다.
# 사용:
#   powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1                       # 느린 파일 뺀 전체 (약 5분)
#   powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1 -Only cards,phases    # 파일 이름에 그 글자가 든 것만
#   powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1 -Only fire -WithSlow  # 느린 파일도 넣기 (그 계산을 직접 고쳤을 때)
#   powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1 -Module M3,S2         # 모듈의 테스트만 (docs/architecture.json — tools/make_architecture.py 가 만든다)
# 결과: 화면 + ..\_test_logs\quick\summary.txt, 실패가 있으면 끝 코드 1
# 파일별 시간은 ..\_test_logs\times.json (전체 테스트가 적은 것)을 읽기만 한다.

param(
    [string]$Only = "",
    [string]$Module = "",
    [switch]$WithSlow,
    [double]$SlowSec = 60,
    [int]$Shards = 4,
    [string]$Godot = ""
)

$ErrorActionPreference = "Stop"
$root = (git -C $PSScriptRoot rev-parse --show-toplevel).Trim()
$parent = Split-Path $root -Parent
$logs = Join-Path $parent "_test_logs\quick"

if ($Godot -eq "") {
    $cands = @($env:GODOT_BIN,
        "C:\Users\koo29\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe",
        "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe")
    foreach ($c in $cands) { if ($c -and (Test-Path $c)) { $Godot = $c; break } }
}
if (-not (Test-Path $Godot)) { throw "Godot 실행 파일을 찾을 수 없다 (-Godot 경로 또는 환경 변수 GODOT_BIN)" }

# 1) 파일 고르기
$times = @{}
$timesPath = Join-Path $parent "_test_logs\times.json"
if (Test-Path $timesPath) {
    (Get-Content $timesPath -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $times[$_.Name] = [double]$_.Value }
}
$files = Get-ChildItem (Join-Path $root "tests") -Filter "test_*.gd" | Where-Object { $_.Name -ne "test_suite.gd" } | ForEach-Object { $_.Name }
# -Only(이름 일부)와 -Module(모듈 번호)을 같이 주면 둘 중 하나에 든 파일
$pick = @{}
if ($Only -ne "") {
    $parts = $Only.Split(",") | ForEach-Object { $_.Trim() -replace "\.gd$", "" } | Where-Object { $_ -ne "" }
    $files | Where-Object { $f = $_; ($parts | Where-Object { $f.Contains($_) }).Count -gt 0 } | ForEach-Object { $pick[$_] = $true }
}
if ($Module -ne "") {
    $archPath = Join-Path $root "docs/architecture.json"
    if (-not (Test-Path $archPath)) { throw "docs/architecture.json 이 없다 — python tools/make_architecture.py 를 먼저 실행" }
    $arch = Get-Content $archPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $ids = $Module.Split(",") | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ -ne "" }
    foreach ($id in $ids) {
        $m = $arch.modules | Where-Object { $_.id -eq $id }
        if (-not $m) { throw "모듈 '$id' 이 없다 (docs/architecture.md 참고)" }
        $m.tests | ForEach-Object { $pick[$_] = $true }
    }
}
if ($Only -ne "" -or $Module -ne "") {
    $files = $files | Where-Object { $pick.ContainsKey($_) }
}
$skipped = @()
if (-not $WithSlow) {
    $skipped = @($files | Where-Object { $times.ContainsKey($_) -and $times[$_] -ge $SlowSec })
    $files = @($files | Where-Object { -not ($times.ContainsKey($_) -and $times[$_] -ge $SlowSec) })
}
$files = @($files)
if ($files.Count -eq 0) {
    Write-Output "돌릴 테스트 파일이 없다 (-Only '$Only' -Module '$Module'). 느려서 뺀 것: $($skipped -join ', ')"
    Write-Output "느린 파일도 돌리려면 -WithSlow"
    exit 0
}

# 2) 묶음 나누기: 지난 시간으로 고르게 (모르는 파일은 20초로 친다)
if ($files.Count -lt $Shards) { $Shards = $files.Count }
$files = $files | Sort-Object { if ($times.ContainsKey($_)) { -$times[$_] } else { -20 } }
$groups = @(); $load = @()
for ($i = 0; $i -lt $Shards; $i++) { $groups += ,@(); $load += 0.0 }
foreach ($f in $files) {
    $k = 0
    for ($i = 1; $i -lt $Shards; $i++) { if ($load[$i] -lt $load[$k]) { $k = $i } }
    $groups[$k] += $f
    $load[$k] += $(if ($times.ContainsKey($f)) { $times[$f] } else { 20.0 })
}
$est = [math]::Round((($load | Measure-Object -Maximum).Maximum) / 60, 1)
Write-Output "빠른 테스트: 파일 $($files.Count)개 · $Shards 묶음 · 예상 약 $est 분"
if ($skipped.Count -gt 0) { Write-Output "느려서 뺀 파일 ($($skipped.Count)): $($skipped -join ', ')" }

# 3) 동시에 돌리기 (지금 폴더 그대로)
New-Item -ItemType Directory -Force $logs | Out-Null
$start = Get-Date
$procs = @()
for ($i = 0; $i -lt $Shards; $i++) {
    if ($groups[$i].Count -eq 0) { continue }
    $log = Join-Path $logs "shard_$i.log"
    $arg = @("--headless", "--path", "`"$root`"", "-s", "res://tests/run_tests.gd", "--", ($groups[$i] -join ","))
    $procs += Start-Process -FilePath $Godot -ArgumentList $arg -RedirectStandardOutput $log -RedirectStandardError (Join-Path $logs "shard_$i.err") -NoNewWindow -PassThru
}
$procs | Wait-Process

# 4) 정리
$pass = 0; $fail = 0; $failed = @()
for ($i = 0; $i -lt $Shards; $i++) {
    $log = Join-Path $logs "shard_$i.log"
    if (-not (Test-Path $log)) { continue }
    foreach ($l in (Get-Content $log -Encoding UTF8)) {
        if ($l -match "^결과: (\d+) 통과, (\d+) 실패") { $pass += [int]$Matches[1]; $fail += [int]$Matches[2] }
        elseif ($l -match "^  실패  ") { $failed += $l.Trim() }
        elseif ($l -match "^        - ") { $failed += "    " + $l.Trim() }
        elseif ($l -match "SCRIPT ERROR|Parse Error") { $failed += "  [shard $i] " + $l.Trim() }
    }
}
$mins = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)
$summary = @("빠른 테스트 · 파일 $($files.Count)개 · $mins 분", "결과: $pass 통과, $fail 실패") + $failed
if ($skipped.Count -gt 0) { $summary += "느려서 뺀 파일: $($skipped -join ', ')" }
$summary | Set-Content (Join-Path $logs "summary.txt") -Encoding UTF8
$summary | ForEach-Object { Write-Output $_ }
if ($fail -gt 0) { exit 1 }
