# 내 컴퓨터에서 AI 컨시어지를 시험하는 테스트 서버 (127.0.0.1 에서만 열려요)
#
#   concierge.html ──POST /concierge──▶ 이 서버 ──요청 파일──▶ queue 폴더 ──▶ AI 역할을 맡은 하위 에이전트
#                  ◀────── JSON 답 ───          ◀──답 파일──
#
# - concierge.html, 홈페이지(stay.html)와 그 이미지, 시험용 concierge-config.js(mode: http) 만 내보냅니다. 저장소의 concierge-config.js 는 바뀌지 않아요.
# - 진짜 AI 키는 쓰지 않습니다. 답은 queue 폴더에 놓인 답 파일(res-<id>.json)에서 가져옵니다.
# 사용법: powershell -ExecutionPolicy Bypass -File scripts/concierge-test-server.ps1 -Queue "C:\...\concierge-queue" [-Port 8791]
param([string]$Queue, [int]$Port = 8791, [int]$WaitSec = 150)

$ErrorActionPreference = 'Stop'
if (-not $Queue) { throw '-Queue 폴더를 알려 주세요.' }
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
New-Item -ItemType Directory -Force -Path $Queue | Out-Null
Get-ChildItem -LiteralPath $Queue -Filter '*.json' -ErrorAction SilentlyContinue | Remove-Item -Force

$testConfig = "window.STAY_ROOT_AI = { mode: 'http', endpoint: '/concierge', model: '', timeoutMs: $(($WaitSec + 10) * 1000) };"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Output "READY http://127.0.0.1:$Port/  queue=$Queue"

function Send-Reply($ctx, [int]$code, [string]$type, [string]$text) {
  $bytes = $utf8.GetBytes($text)
  $ctx.Response.StatusCode = $code
  $ctx.Response.ContentType = "$type; charset=utf-8"
  $ctx.Response.Headers.Add('Cache-Control', 'no-store')
  $ctx.Response.ContentLength64 = $bytes.Length
  $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $ctx.Response.Close()
}

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  try {
    $path = $ctx.Request.Url.AbsolutePath
    if ($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/concierge') {
      $reader = New-Object System.IO.StreamReader($ctx.Request.InputStream, $utf8)
      $body = $reader.ReadToEnd()
      $id = [guid]::NewGuid().ToString('N').Substring(0, 8)
      $tmp = Join-Path $Queue "req-$id.tmp"; $req = Join-Path $Queue "req-$id.json"; $res = Join-Path $Queue "res-$id.json"
      [IO.File]::WriteAllText($tmp, $body, $utf8); Move-Item -LiteralPath $tmp -Destination $req
      Write-Output "$(Get-Date -Format HH:mm:ss) 요청 $id 받음 ($($body.Length)자)"
      $until = (Get-Date).AddSeconds($WaitSec); $answer = $null
      while ((Get-Date) -lt $until) {
        if (Test-Path -LiteralPath $res) { Start-Sleep -Milliseconds 150; $answer = [IO.File]::ReadAllText($res, $utf8); break }
        Start-Sleep -Milliseconds 300
      }
      if ($answer) { Send-Reply $ctx 200 'application/json' $answer; Write-Output "$(Get-Date -Format HH:mm:ss) 답 $id 보냄" }
      else { Remove-Item -LiteralPath $req -Force -ErrorAction SilentlyContinue; Send-Reply $ctx 504 'application/json' '{"error":"시간 안에 답이 오지 않았어요"}'; Write-Output "$(Get-Date -Format HH:mm:ss) 답 $id 시간 초과" }
    }
    elseif ($path -eq '/concierge-config.js') { Send-Reply $ctx 200 'text/javascript' $testConfig }
    elseif ($path -eq '/stay.html') { Send-Reply $ctx 200 'text/html' ([IO.File]::ReadAllText((Join-Path $root 'stay.html'), $utf8)) }
    elseif ($path -match '^/images/[A-Za-z0-9_-]+\.jpg$') {
      $file = Join-Path $root ($path.TrimStart('/') -replace '/', '\')
      if (Test-Path -LiteralPath $file) { $b = [IO.File]::ReadAllBytes($file); $ctx.Response.ContentType = 'image/jpeg'; $ctx.Response.ContentLength64 = $b.Length; $ctx.Response.OutputStream.Write($b, 0, $b.Length); $ctx.Response.Close() } else { Send-Reply $ctx 404 'text/plain' 'not found' }
    }
    elseif ($path -eq '/' -or $path -eq '/concierge.html') { Send-Reply $ctx 200 'text/html' ([IO.File]::ReadAllText((Join-Path $root 'concierge.html'), $utf8)) }
    else { Send-Reply $ctx 404 'text/plain' 'not found' }
  } catch { try { Send-Reply $ctx 500 'application/json' '{"error":"서버 오류"}' } catch {}; Write-Output "오류: $($_.Exception.Message)" }
}
