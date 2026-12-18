# STAY ROOT 홈페이지(stay.html)를 내 컴퓨터에서 가입·로그인과 함께 시험하는 테스트 서버 (127.0.0.1 에서만 열려요)
#
# - 가입은 아이디와 비밀번호만 받아요. 이름·전화번호·이메일은 받지 않아요.
# - 비밀번호는 그대로 저장하지 않아요. 사람마다 다른 소금(salt)을 섞어 PBKDF2-SHA256으로 12만 번 돌린 해시만 저장해요.
#   해시에서 비밀번호를 되돌릴 수 없어요.
# - 가입자는 private\stay-users.json, 로그인한 사람의 추천 기록(노을지기 대화·여행 맞춤 정보 결과)은 private\stay-records.json 에 저장해요.
#   브라우저에는 저장하지 않아요. private\ 폴더는 .gitignore 에 있어서 GitHub에 올라가지 않아요.
# - 로그인하면 임시 열쇠(token)를 주고 서버 메모리에만 둬요. 서버를 끄면 모두 로그아웃돼요.
# - 시험용이에요. 실제로 공개하려면 https 와 전용 서버가 필요해요.
#
# 사용법: powershell -ExecutionPolicy Bypass -File scripts/stay-test-server.ps1 [-Port 8794]
#         그다음 브라우저에서 http://127.0.0.1:8794/ 을 열어요.
param([int]$Port = 8794)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$usersFile = Join-Path $root 'private\stay-users.json'
$recordsFile = Join-Path $root 'private\stay-records.json'
$HASH_ITER = 120000
$MAX_RECORDS = 100
$SOURCES = 'concierge', 'planner'
$CATEGORIES = '맛집', '가 볼 곳', '질문', '행사·맛집'
$TRANSPORTS = '자동차', '버스(대중교통)', '걸어서', '자전거', '선택 안 함'
$TIMES = '아침', '낮', '노을 무렵', '저녁', '상관없음'
$COMPANIONS = '혼자', '커플', '가족(아이와)', '부모님과', '친구와', '선택 안 함'

function Now { Get-Date -Format HH:mm:ss }
function Read-File([string]$f) { if (Test-Path -LiteralPath $f) { return [IO.File]::ReadAllText($f, $utf8) | ConvertFrom-Json } return $null }
function Write-File([string]$f, $obj) {   # 쓰다가 꺼져도 파일이 깨지지 않게, 임시 파일에 쓰고 바꿔 끼워요
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $f) | Out-Null
  $tmp = "$f.tmp"
  [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 8), $utf8)
  Move-Item -LiteralPath $tmp -Destination $f -Force
}

# ---------- 저장된 가입자·기록 불러오기 ----------
$users = New-Object System.Collections.ArrayList
$u0 = Read-File $usersFile
if ($u0) { foreach ($u in @($u0.users)) { if ($u) { [void]$users.Add($u) } } }
$records = @{}   # 아이디 -> ArrayList
$r0 = Read-File $recordsFile
if ($r0 -and $r0.records) { foreach ($p in $r0.records.PSObject.Properties) { $l = New-Object System.Collections.ArrayList; foreach ($x in @($p.Value)) { if ($x -and $x.id) { [void]$l.Add($x) } }; $records[$p.Name] = $l } }
function Save-Users { Write-File $usersFile ([pscustomobject]@{ users = @($users) }) }
function Save-Records { $o = [ordered]@{}; foreach ($k in $records.Keys) { $o[$k] = @($records[$k]) }; Write-File $recordsFile ([pscustomobject]@{ records = [pscustomobject]$o }) }

# ---------- 비밀번호 해시 ----------
function New-Bytes([int]$n) { $b = New-Object byte[] $n; $r = New-Object System.Security.Cryptography.RNGCryptoServiceProvider; $r.GetBytes($b); $r.Dispose(); , $b }
function Get-PwHash([string]$pw, [byte[]]$salt, [int]$iter) {
  $k = New-Object System.Security.Cryptography.Rfc2898DeriveBytes($pw, $salt, $iter, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
  try { [Convert]::ToBase64String($k.GetBytes(32)) } finally { $k.Dispose() }
}
function Test-Same([string]$a, [string]$b) {   # 걸린 시간으로 답을 짐작하지 못하게, 끝까지 비교해요
  if ($a.Length -ne $b.Length) { return $false }
  $d = 0; for ($i = 0; $i -lt $a.Length; $i++) { $d = $d -bor ([int][char]$a[$i] -bxor [int][char]$b[$i]) }
  return ($d -eq 0)
}
$dummySalt = New-Bytes 16

# ---------- 로그인 상태 ----------
$sessions = @{}   # token -> @{ id; exp }
$fails = @{}      # 아이디 -> @{ n; until }  (5번 틀리면 1분 쉬어요)
function New-Token { -join ((New-Bytes 32) | ForEach-Object { $_.ToString('x2') }) }
function Start-Session([string]$id) { $t = New-Token; $sessions[$t] = @{ id = $id; exp = (Get-Date).AddHours(8) }; return $t }
function Get-Session($ctx) {
  $h = [string]$ctx.Request.Headers['Authorization']
  if ($h -match '^Bearer ([0-9a-f]{64})$') { $s = $sessions[$Matches[1]]; if ($s -and (Get-Date) -lt $s.exp) { return @{ token = $Matches[1]; id = $s.id } } }
  return $null
}

# ---------- 보내고 받기 ----------
function Send-Bytes($ctx, [int]$code, [string]$type, [byte[]]$bytes) {
  try {
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = $type
    $ctx.Response.Headers.Add('Cache-Control', 'no-store')
    $ctx.Response.Headers.Add('X-Content-Type-Options', 'nosniff')
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
  } catch { }
}
function Send-Json($ctx, [int]$code, $obj) { Send-Bytes $ctx $code 'application/json; charset=utf-8' $utf8.GetBytes(($obj | ConvertTo-Json -Compress -Depth 8)) }
function Read-Json($ctx, [int]$max) {
  if ($ctx.Request.ContentLength64 -le 0 -or $ctx.Request.ContentLength64 -gt $max) { return $null }
  try { return ((New-Object System.IO.StreamReader($ctx.Request.InputStream, $utf8)).ReadToEnd() | ConvertFrom-Json) } catch { return $null }
}
function Test-Date([string]$s) { $d = [datetime]::MinValue; return ($s -match '^\d{4}-\d{2}-\d{2}$' -and [datetime]::TryParseExact($s, 'yyyy-MM-dd', $null, 'None', [ref]$d)) }
function Cut($v, [int]$n) { $t = ([string]$v).Trim() -replace '[\x00-\x08\x0B\x0C\x0E-\x1F]', ''; if ($t.Length -gt $n) { $t = $t.Substring(0, $n) }; return $t }
function Pick($v, $allowed, $def) { $t = [string]$v; if ($t -cin $allowed) { return $t } return $def }
# 받은 기록에서 표에 있는 칸만, 정해진 값·길이만 골라 담아요 (그 밖의 것은 버려요). 번호·날짜시간은 서버가 정해요.
function Clean-Record($in) {
  if (-not $in) { return $null }
  $src = [string]$in.source; $cat = [string]$in.category
  if ($src -cnotin $SOURCES -or $cat -cnotin $CATEGORIES) { return $null }
  $c = $in.conditions
  $cond = [ordered]@{
    transport = Pick $c.transport $TRANSPORTS '선택 안 함'
    time      = Pick $c.time $TIMES '상관없음'
    companion = Pick $c.companion $COMPANIONS '선택 안 함'
  }
  if ($src -eq 'concierge') { $cond.want = Cut $c.want 30 }
  else {
    if (-not (Test-Date ([string]$c.start)) -or -not (Test-Date ([string]$c.end))) { return $null }
    $cond.start = [string]$c.start; $cond.end = [string]$c.end; $cond.region = Cut $c.region 20
  }
  $items = New-Object System.Collections.ArrayList
  foreach ($it in @($in.items | Select-Object -First 10)) {
    if (-not $it) { continue }
    $nm = Cut $it.name 60; $rs = Cut $it.reason 240
    if ($nm -and $rs) { [void]$items.Add([pscustomobject]@{ name = $nm; kind = (Cut $it.kind 10); distance = (Cut $it.distance 40); reason = $rs }) }
  }
  $q = Cut $in.question 300
  if (-not $q) { return $null }
  $now = [DateTime]::UtcNow.AddHours(9)
  $hex = -join ((New-Bytes 3) | ForEach-Object { $_.ToString('x2') })
  return [pscustomobject]@{
    id = 'r-' + $now.ToString('yyyyMMdd') + '-' + $hex
    createdAt = $now.ToString('yyyy-MM-ddTHH:mm:ss') + '+09:00'
    source = $src; category = $cat
    conditions = [pscustomobject]$cond
    question = $q
    answer = (Cut $in.answer 600)
    items = $items
    answerSource = (Cut $in.answerSource 20)
  }
}

# ---------- API ----------
function Handle-Api($ctx, [string]$path) {
  $method = $ctx.Request.HttpMethod
  if ($method -eq 'GET' -and $path -eq '/api/health') { Send-Json $ctx 200 @{ ok = $true }; return }

  if ($method -eq 'POST' -and ($path -eq '/api/signup' -or $path -eq '/api/login')) {
    $in = Read-Json $ctx 2000
    if (-not $in) { Send-Json $ctx 400 @{ error = '요청 형식이 맞지 않아요' }; return }
    $id = ([string]$in.id).Trim().ToLowerInvariant(); $pw = [string]$in.password
    if ($path -eq '/api/signup') {
      if ($id -notmatch '^[a-z0-9_]{4,20}$') { Send-Json $ctx 400 @{ error = '아이디는 영문 소문자·숫자·밑줄(_)로 4~20자예요' }; return }
      if ($pw.Length -lt 8 -or $pw.Length -gt 64) { Send-Json $ctx 400 @{ error = '비밀번호는 8~64자로 적어 주세요' }; return }
      if ($pw.ToLowerInvariant() -eq $id) { Send-Json $ctx 400 @{ error = '비밀번호를 아이디와 다르게 정해 주세요' }; return }
      if ($users | Where-Object { $_.id -eq $id }) { Send-Json $ctx 409 @{ error = '이미 쓰고 있는 아이디예요' }; return }
      $salt = New-Bytes 16
      [void]$users.Add([pscustomobject]@{ id = $id; alg = 'PBKDF2-SHA256'; iter = $HASH_ITER; salt = [Convert]::ToBase64String($salt); hash = (Get-PwHash $pw $salt $HASH_ITER); createdAt = (Get-Date).ToString('s') })
      Save-Users
      Write-Output "$(Now) 가입: $id"
      Send-Json $ctx 200 @{ ok = $true; id = $id; token = (Start-Session $id) }
      return
    }
    # 로그인: 없는 아이디여도 같은 계산을 해서, 아이디가 있는지 알아내지 못하게 해요
    $f = $fails[$id]
    if ($f -and $f.n -ge 5 -and (Get-Date) -lt $f.until) { Send-Json $ctx 429 @{ error = '여러 번 틀렸어요. 1분 뒤에 다시 해 주세요' }; return }
    $u = $users | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if ($u) { $salt = [Convert]::FromBase64String([string]$u.salt); $iter = [int]$u.iter } else { $salt = $dummySalt; $iter = $HASH_ITER }
    $calc = Get-PwHash $pw $salt $iter
    if ($u -and (Test-Same $calc ([string]$u.hash))) {
      $fails.Remove($id)
      Write-Output "$(Now) 로그인: $id"
      Send-Json $ctx 200 @{ ok = $true; id = $id; token = (Start-Session $id) }
    } else {
      $n = 1; if ($f) { $n = $f.n + 1 }
      $fails[$id] = @{ n = $n; until = (Get-Date).AddSeconds(60) }
      $shown = if ($id -match '^[a-z0-9_]{4,20}$') { $id } else { '(형식이 맞지 않는 아이디)' }   # 비밀번호를 아이디 칸에 잘못 적어도 화면 기록에 남지 않게
      Write-Output "$(Now) 로그인 실패: $shown ($n)"
      Send-Json $ctx 401 @{ error = '아이디 또는 비밀번호가 맞지 않아요' }
    }
    return
  }

  $s = Get-Session $ctx
  if (-not $s) { Send-Json $ctx 401 @{ error = '로그인이 필요해요' }; return }
  $list = $records[$s.id]
  if ($method -eq 'GET' -and $path -eq '/api/me') { Send-Json $ctx 200 @{ ok = $true; id = $s.id }; return }
  if ($method -eq 'POST' -and $path -eq '/api/logout') { $sessions.Remove($s.token); Send-Json $ctx 200 @{ ok = $true }; return }
  # 기록은 언제나 '로그인한 사람(서버가 열쇠로 확인한 아이디)'의 목록 안에서만 찾고 지워요
  if ($method -eq 'GET' -and $path -eq '/api/records') {   # 목록: 요약만
    $arr = New-Object System.Collections.ArrayList
    if ($list) { foreach ($r in $list) { [void]$arr.Add([pscustomobject]@{ id = $r.id; createdAt = $r.createdAt; source = $r.source; category = $r.category; conditions = $r.conditions; question = $r.question; itemCount = @($r.items).Count }) } }
    Send-Json $ctx 200 @{ ok = $true; records = $arr }; return
  }
  if ($path -match '^/api/records/(r-\d{8}-[0-9a-f]{6})$') {
    $rid = $Matches[1]
    $rec = $null; if ($list) { $rec = $list | Where-Object { $_.id -eq $rid } | Select-Object -First 1 }
    if (-not $rec) { Send-Json $ctx 404 @{ error = '기록을 찾을 수 없어요' }; return }
    if ($method -eq 'GET') { Send-Json $ctx 200 @{ ok = $true; record = $rec }; return }
    if ($method -eq 'DELETE') { $list.Remove($rec); Save-Records; Write-Output "$(Now) 기록 지움: $($s.id) $rid"; Send-Json $ctx 200 @{ ok = $true }; return }
  }
  if ($method -eq 'POST' -and $path -eq '/api/records') {
    $rec = Clean-Record (Read-Json $ctx 20000)
    if (-not $rec) { Send-Json $ctx 400 @{ error = '저장할 기록이 맞지 않아요' }; return }
    if (-not $list) { $list = New-Object System.Collections.ArrayList; $records[$s.id] = $list }
    $list.Insert(0, $rec)
    while ($list.Count -gt $MAX_RECORDS) { $list.RemoveAt($list.Count - 1) }
    Save-Records
    Write-Output "$(Now) 기록 저장: $($s.id) $($rec.id) ($($rec.source) · $($rec.category))"
    Send-Json $ctx 200 @{ ok = $true; id = $rec.id }
    return
  }
  if ($method -eq 'DELETE' -and $path -eq '/api/records') { $records.Remove($s.id); Save-Records; Send-Json $ctx 200 @{ ok = $true }; return }
  if ($method -eq 'DELETE' -and $path -eq '/api/account') {
    $u = $users | Where-Object { $_.id -eq $s.id } | Select-Object -First 1
    if ($u) { $users.Remove($u) }
    $records.Remove($s.id)
    foreach ($t in @($sessions.Keys)) { if ($sessions[$t].id -eq $s.id) { $sessions.Remove($t) } }
    Save-Users; Save-Records
    Write-Output "$(Now) 탈퇴: $($s.id)"
    Send-Json $ctx 200 @{ ok = $true }
    return
  }
  Send-Json $ctx 404 @{ error = 'not found' }
}

# ---------- 화면 파일: 정해 둔 것만 내보내요 (private·scripts·.git 등은 절대 안 보냄) ----------
$TYPES = @{ '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.json' = 'application/json; charset=utf-8'; '.jpg' = 'image/jpeg'; '.png' = 'image/png' }
$ALLOW = '^/(stay\.html|concierge\.html|kakao-config\.js|supabase-config\.js|concierge-config\.js|weather\.json|tour\.json|images/[A-Za-z0-9_-]+\.(jpg|png)|data/[A-Za-z0-9_-]+\.json)$'
function Handle-Request($ctx) {
  $path = $ctx.Request.Url.AbsolutePath
  if ($path.StartsWith('/api/')) { Handle-Api $ctx $path; return }
  if ($path -eq '/') { $path = '/stay.html' }
  if ($ctx.Request.HttpMethod -ne 'GET' -or $path -notmatch $ALLOW) { Send-Json $ctx 404 @{ error = 'not found' }; return }
  $file = Join-Path $root ($path.TrimStart('/') -replace '/', '\')
  if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { Send-Json $ctx 404 @{ error = 'not found' }; return }
  Send-Bytes $ctx 200 $TYPES[[IO.Path]::GetExtension($file)] ([IO.File]::ReadAllBytes($file))
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Output "READY http://127.0.0.1:$Port/  (가입자: private\stay-users.json, 기록: private\stay-records.json)"
while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  try { Handle-Request $ctx } catch { Write-Output "오류: $($_.Exception.Message)"; Send-Json $ctx 500 @{ error = '서버 오류' } }
}
