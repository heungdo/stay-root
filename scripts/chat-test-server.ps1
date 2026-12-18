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

$testConfig = "window.OLLE_AI = { mode: 'off', endpoint: '', model: '', timeoutMs: 15000 };`r`nwindow.OLLE_CHAT = { mode: 'http', endpoint: '/chat', timeoutMs: $(($WaitSec + 10) * 1000) };"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Output "READY http://127.0.0.1:$Port/  queue=$Queue"

$pending = New-Object System.Collections.ArrayList   # 답을 기다리는 질문들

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
