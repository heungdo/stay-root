# 내 컴퓨터에서 "오름 도우미" 챗봇을 시험하는 테스트 서버 (127.0.0.1 에서만 열려요)
#
#   앱(index.html) ──POST /chat──▶ 이 서버 ──요청 파일(req-<id>.json)──▶ queue 폴더 ──▶ 챗봇 역할을 맡은 하위 에이전트
#                  ◀──── JSON 답 ────        ◀──── 답 파일(res-<id>.json) ────
#
# - 이 서버가 내보내는 것: index.html, 시험용 config.js(챗봇만 mode: http), data/oreums.json, images/ 그림.
#   저장소의 config.js 는 바뀌지 않아요.
# - 진짜 AI 키는 쓰지 않습니다. 답은 queue 폴더에 놓인 답 파일에서 가져옵니다.
# - 챗봇 규칙은 prompts/system-prompt.md 에 있어요. 요청 파일의 dataFile 이 챗봇이 읽을 oreums.json 입니다.
# - 답을 기다리는 동안에도 다른 요청(그림 등)을 받을 수 있게, 대기 중인 질문을 따로 관리합니다.
# 사용법: powershell -ExecutionPolicy Bypass -File scripts/chat-test-server.ps1 -Queue "C:\...\chat-queue" [-Port 8792]
param([string]$Queue, [int]$Port = 8792, [int]$WaitSec = 120)

$ErrorActionPreference = 'Stop'
if (-not $Queue) { throw '-Queue 폴더를 알려 주세요.' }
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$dataFile = Join-Path $root 'data\oreums.json'
New-Item -ItemType Directory -Force -Path $Queue | Out-Null
Get-ChildItem -LiteralPath $Queue -File -ErrorAction SilentlyContinue | Remove-Item -Force

$testConfig = "window.OLLE_AI = { mode: 'off', endpoint: '', model: '', timeoutMs: 15000 };`r`nwindow.OLLE_CHAT = { mode: 'http', endpoint: '/chat', timeoutMs: $(($WaitSec + 10) * 1000) };`r`nwindow.OLLE_AUTH = { mode: 'supabase', endpoint: '', supabaseUrl: 'https://qfhtphazdxjfcnppogfd.supabase.co', supabaseKey: 'sb_publishable_8lX4zpoYGDykzk1nE1-vgw_JoN_3hKY' };"   # 시험할 때는 Supabase 연결을 켜요 (공개용 키만 있어요). 예전 JSON 파일 방식은 mode: 'http', endpoint: '/api'
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Output "READY http://127.0.0.1:$Port/  queue=$Queue"

$pending = New-Object System.Collections.ArrayList   # 답을 기다리는 질문들

# ---------- 가입·로그인 (시험용) ----------
# - 가입자 정보는 이 서버의 JSON 파일(private\users.json)에만 저장합니다. 브라우저에는 아무것도 저장하지 않아요.
# - 비밀번호는 저장하지 않고, 소금(salt)을 섞어 PBKDF2-SHA256으로 12만 번 돌린 해시만 저장합니다. 해시에서 비밀번호를 되돌릴 수 없어요.
# - private\ 폴더는 .gitignore 에 있어서 GitHub에 올라가지 않습니다.
# - 로그인하면 임시 열쇠(token)를 주고, 서버 메모리에만 둡니다. 서버를 끄면 모두 로그아웃돼요.
# - 127.0.0.1(내 컴퓨터)에서만 열리는 시험용이에요. 실제로 공개할 때는 https 와 전용 서버가 필요합니다.
$usersFile = Join-Path $root 'private\users.json'
$HASH_ITER = 120000
$users = New-Object System.Collections.ArrayList
if (Test-Path -LiteralPath $usersFile) {
  $loaded = [IO.File]::ReadAllText($usersFile, $utf8) | ConvertFrom-Json
  foreach ($u in @($loaded.users)) { if ($u) { [void]$users.Add($u) } }
}
$sessions = @{}      # token -> @{ id; exp }
$fails = @{}         # id -> @{ n; until }  (비밀번호를 5번 틀리면 1분 쉬어요)
$dummySalt = New-Object byte[] 16

function Save-Users {
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $usersFile) | Out-Null
  $tmp = "$usersFile.tmp"
  [IO.File]::WriteAllText($tmp, (@{ users = @($users) } | ConvertTo-Json -Depth 8), $utf8)
  Move-Item -LiteralPath $tmp -Destination $usersFile -Force
}
function New-Salt { $b = New-Object byte[] 16; $r = New-Object System.Security.Cryptography.RNGCryptoServiceProvider; $r.GetBytes($b); $r.Dispose(); , $b }
function Get-PwHash([string]$pw, [byte[]]$salt, [int]$iter) {
  $k = New-Object System.Security.Cryptography.Rfc2898DeriveBytes($pw, $salt, $iter, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
  try { [Convert]::ToBase64String($k.GetBytes(32)) } finally { $k.Dispose() }
}
function Test-Same([string]$a, [string]$b) {   # 걸린 시간으로 답을 짐작하지 못하게, 끝까지 비교해요
  if ($a.Length -ne $b.Length) { return $false }
  $d = 0; for ($i = 0; $i -lt $a.Length; $i++) { $d = $d -bor ([int][char]$a[$i] -bxor [int][char]$b[$i]) }
  return ($d -eq 0)
}
function New-Token { $b = New-Object byte[] 32; $r = New-Object System.Security.Cryptography.RNGCryptoServiceProvider; $r.GetBytes($b); $r.Dispose(); -join ($b | ForEach-Object { $_.ToString('x2') }) }
function Send-Json($ctx, [int]$code, $obj) { Send-Text $ctx $code 'application/json' ($obj | ConvertTo-Json -Compress -Depth 8) }
function Read-Json($ctx, [int]$max) {
  if ($ctx.Request.ContentLength64 -gt $max) { return $null }
  try { return ((New-Object System.IO.StreamReader($ctx.Request.InputStream, $utf8)).ReadToEnd() | ConvertFrom-Json) } catch { return $null }
}
function Get-Session($ctx) {
  $h = [string]$ctx.Request.Headers['Authorization']
  if ($h -match '^Bearer ([0-9a-f]{64})$') { $s = $sessions[$Matches[1]]; if ($s -and (Get-Date) -lt $s.exp) { return @{ token = $Matches[1]; id = $s.id } } }
  return $null
}
function Start-Session([string]$id) { $t = New-Token; $sessions[$t] = @{ id = $id; exp = (Get-Date).AddHours(8) }; return $t }
function Clean-Word($v) { $t = [string]$v; if ($t -match '^[a-z0-9_-]{1,12}$') { return $t } else { return $null } }
function Clean-Record($r) {   # 받은 기록에서 앱이 쓰는 칸만 골라 담아요 (그 밖의 글은 버려요)
  if (-not $r) { return $null }
  $comp = [string]$r.companion
  if ($comp -notin 'couple', 'friends', 'kids', 'parents', 'solo') { return $null }
  $days = [string]$r.days; if ($days -notin '2박 3일', '3박 4일', '더 길게') { $days = '3박 4일' }
  $plan = @(); foreach ($p in @($r.plan | Select-Object -First 4)) { if (([string]$p.id) -match '^[a-z0-9-]{1,40}$' -and ([string]$p.slot) -in '아침', '낮', '노을', '밤') { $plan += [pscustomobject]@{ id = [string]$p.id; slot = [string]$p.slot } } }
  $vis = @(); foreach ($v in @($r.visited | Select-Object -First 40)) { if (([string]$v) -match '^[a-z0-9-]{1,40}$') { $vis += [string]$v } }
  return [pscustomobject]@{ companion = $comp; days = $days; prefs = [pscustomobject]@{ walk = (Clean-Word $r.prefs.walk); time = (Clean-Word $r.prefs.time); view = (Clean-Word $r.prefs.view) }; plan = $plan; visited = $vis; updatedAt = (Get-Date).ToString('s') }
}
function Handle-Api($ctx, [string]$path) {
  $method = $ctx.Request.HttpMethod
  if ($method -eq 'POST' -and ($path -eq '/api/signup' -or $path -eq '/api/login')) {
    $in = Read-Json $ctx 2000
    if (-not $in) { Send-Json $ctx 400 @{ error = '요청 형식이 맞지 않아요' }; return }
    $id = ([string]$in.id).Trim().ToLowerInvariant(); $pw = [string]$in.password
    if ($path -eq '/api/signup') {
      if ($id -notmatch '^[a-z0-9_]{3,20}$') { Send-Json $ctx 400 @{ error = '아이디는 영문 소문자·숫자·밑줄(_) 3~20자로 적어 주세요' }; return }
      if ($pw.Length -lt 8 -or $pw.Length -gt 64) { Send-Json $ctx 400 @{ error = '비밀번호는 8~64자로 적어 주세요' }; return }
      if ($users | Where-Object { $_.id -eq $id }) { Send-Json $ctx 409 @{ error = '이미 쓰고 있는 아이디예요' }; return }
      $salt = New-Salt
      [void]$users.Add([pscustomobject]@{ id = $id; alg = 'PBKDF2-SHA256'; iter = $HASH_ITER; salt = [Convert]::ToBase64String($salt); hash = (Get-PwHash $pw $salt $HASH_ITER); createdAt = (Get-Date).ToString('s'); record = $null })
      Save-Users
      Write-Output "$(Now) 가입: $id"
      Send-Json $ctx 200 @{ ok = $true; id = $id; token = (Start-Session $id); record = $null }
      return
    }
    # 로그인: 아이디가 없어도 있는 것처럼 같은 일을 해서(시간·말투 모두), 아이디가 있는지 알아내지 못하게 해요
    $f = $fails[$id]
    if ($f -and $f.n -ge 5 -and (Get-Date) -lt $f.until) { Send-Json $ctx 429 @{ error = '여러 번 틀렸어요. 1분 뒤에 다시 해 주세요' }; return }
    $u = $users | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if ($u) { $salt = [Convert]::FromBase64String([string]$u.salt); $iter = [int]$u.iter } else { $salt = $dummySalt; $iter = $HASH_ITER }
    $calc = Get-PwHash $pw $salt $iter
    if ($u -and (Test-Same $calc ([string]$u.hash))) {
      $fails.Remove($id)
      Write-Output "$(Now) 로그인: $id"
      Send-Json $ctx 200 @{ ok = $true; id = $id; token = (Start-Session $id); record = $u.record }
    } else {
      $n = 1; if ($f) { $n = $f.n + 1 }
      $fails[$id] = @{ n = $n; until = (Get-Date).AddSeconds(60) }
      $shown = if ($id -match '^[a-z0-9_]{3,20}$') { $id } else { '(형식이 맞지 않는 아이디)' }   # 비밀번호를 아이디 칸에 잘못 적어도 기록에 남지 않게
      Write-Output "$(Now) 로그인 실패: $shown ($n)"
      Send-Json $ctx 401 @{ error = '아이디 또는 비밀번호가 맞지 않아요' }
    }
    return
  }
  $s = Get-Session $ctx
  if (-not $s) { Send-Json $ctx 401 @{ error = '로그인이 필요해요' }; return }
  if ($method -eq 'POST' -and $path -eq '/api/logout') { $sessions.Remove($s.token); Send-Json $ctx 200 @{ ok = $true }; return }
  if ($method -eq 'PUT' -and $path -eq '/api/record') {
    $in = Read-Json $ctx 20000
    $rec = Clean-Record $in
    if (-not $rec) { Send-Json $ctx 400 @{ error = '저장할 기록이 맞지 않아요' }; return }
    $u = $users | Where-Object { $_.id -eq $s.id } | Select-Object -First 1
    if ($u) { $u.record = $rec; Save-Users }
    Send-Json $ctx 200 @{ ok = $true }
    return
  }
  Send-Json $ctx 404 @{ error = 'not found' }
}

function Send-Bytes($ctx, [int]$code, [string]$type, [byte[]]$bytes) {
  try {
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = $type
    $ctx.Response.Headers.Add('Cache-Control', 'no-store')
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
  } catch { }   # 화면이 먼저 닫혔으면 보낼 곳이 없어요
}
function Send-Text($ctx, [int]$code, [string]$type, [string]$text) { Send-Bytes $ctx $code "$type; charset=utf-8" $utf8.GetBytes($text) }
function Now { Get-Date -Format HH:mm:ss }

function Handle-Request($ctx) {
  $path = $ctx.Request.Url.AbsolutePath
  if ($path.StartsWith('/api/')) { Handle-Api $ctx $path; return }
  if ($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/chat') {
    if ($ctx.Request.ContentLength64 -gt 20000) { Send-Text $ctx 413 'application/json' '{"error":"질문이 너무 길어요"}'; return }
    $body = (New-Object System.IO.StreamReader($ctx.Request.InputStream, $utf8)).ReadToEnd()
    try { $in = $body | ConvertFrom-Json } catch { Send-Text $ctx 400 'application/json' '{"error":"형식이 맞지 않아요"}'; return }
    $q = ([string]$in.question).Trim()
    if (-not $q -or $q.Length -gt 300) { Send-Text $ctx 400 'application/json' '{"error":"질문을 확인해 주세요"}'; return }
    $hist = @()
    foreach ($h in @($in.history | Select-Object -Last 10)) {
      $t = [string]$h.text
      if ($t) { $hist += [pscustomobject]@{ role = $(if ($h.role -eq 'user') { 'user' } else { 'bot' }); text = $t.Substring(0, [Math]::Min(400, $t.Length)) } }
    }
    $id = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $tmp = Join-Path $Queue "req-$id.tmp"; $req = Join-Path $Queue "req-$id.json"; $res = Join-Path $Queue "res-$id.json"
    $json = [pscustomobject]@{ id = $id; question = $q; history = $hist; dataFile = $dataFile } | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText($tmp, $json, $utf8); Move-Item -LiteralPath $tmp -Destination $req
    [void]$pending.Add(@{ ctx = $ctx; id = $id; req = $req; res = $res; until = (Get-Date).AddSeconds($WaitSec) })
    Write-Output "$(Now) 질문 $id 받음: $q"
    return
  }
  if ($path -eq '/config.js') { Send-Text $ctx 200 'text/javascript' $testConfig }
  elseif ($path -eq '/' -or $path -eq '/index.html') { Send-Text $ctx 200 'text/html' ([IO.File]::ReadAllText((Join-Path $root 'index.html'), $utf8)) }
  elseif ($path -eq '/data/oreums.json') { Send-Text $ctx 200 'application/json' ([IO.File]::ReadAllText($dataFile, $utf8)) }
  elseif ($path -match '^/images/[A-Za-z0-9_-]+\.(png|jpg)$') {
    $file = Join-Path $root ($path.TrimStart('/') -replace '/', '\')
    if (Test-Path -LiteralPath $file) { Send-Bytes $ctx 200 $(if ($path.EndsWith('.png')) { 'image/png' } else { 'image/jpeg' }) ([IO.File]::ReadAllBytes($file)) }
    else { Send-Text $ctx 404 'text/plain' 'not found' }
  }
  else { Send-Text $ctx 404 'text/plain' 'not found' }
}

function Check-Pending {
  foreach ($p in @($pending)) {
    $done = $false
    if (Test-Path -LiteralPath $p.res) {
      try {   # 답 파일이 아직 쓰이는 중이면 읽기·해석에 실패하니, 다음 확인 때 다시 봐요
        $j = [IO.File]::ReadAllText($p.res, $utf8) | ConvertFrom-Json
        $a = ([string]$j.answer).Trim()
        if ($a.Length -gt 1500) { $a = $a.Substring(0, 1500) }
        $out = @{ answer = $a }
        if ($j.course -and $j.course.stops) {   # 코스 카드: 필요한 칸만 골라서 그대로 전달 (오름 id가 진짜인지는 화면에서 다시 확인해요)
          $stops = @()
          foreach ($s in @($j.course.stops | Select-Object -First 4)) { $stops += [pscustomobject]@{ id = [string]$s.id; reason = ([string]$s.reason).Trim() } }
          $cd = $j.course.conditions
          $out.course = [pscustomobject]@{ conditions = [pscustomobject]@{ transport = [string]$cd.transport; time = [string]$cd.time; party = [string]$cd.party }; stops = $stops }
        }
        if ($a -or $out.course) {
          Send-Text $p.ctx 200 'application/json' ($out | ConvertTo-Json -Compress -Depth 6)
          Write-Output "$(Now) 답 $($p.id) 보냄"; $done = $true
        }
      } catch { }
    }
    if (-not $done -and (Get-Date) -gt $p.until) {
      Remove-Item -LiteralPath $p.req -Force -ErrorAction SilentlyContinue
      Send-Text $p.ctx 504 'application/json' '{"error":"시간 안에 답이 오지 않았어요"}'
      Write-Output "$(Now) 답 $($p.id) 시간 초과"; $done = $true
    }
    if ($done) { $pending.Remove($p) }
  }
}

$task = $listener.GetContextAsync()
while ($listener.IsListening) {
  $got = $false
  try { $got = $task.Wait(250) } catch { $task = $listener.GetContextAsync(); continue }
  if ($got) {
    $ctx = $task.Result; $task = $listener.GetContextAsync()
    try { Handle-Request $ctx } catch { Write-Output "오류: $($_.Exception.Message)"; Send-Text $ctx 500 'application/json' '{"error":"서버 오류"}' }
  }
  Check-Pending
}
