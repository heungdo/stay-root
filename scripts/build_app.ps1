# 앱 화면(index.html)을 만듭니다.
# scripts/app_template.html의 /*OREUMS_JSON*/ 자리에 오름 데이터를 그대로 넣습니다.
# 데이터를 파일 안에 넣어 두기 때문에, 서버 없이 index.html을 바로 열어도 동작합니다.
#
# 사용법 (저장소 맨 위 폴더에서)
#   powershell -File scripts/build_app.ps1
#   powershell -File scripts/build_app.ps1 -Source "..\003 2일차 - git\oreums.json"   # 오름 저장소의 최신 파일로 갱신
#
# -Source를 주면 그 파일을 data/oreums.json으로 먼저 복사한 뒤 만듭니다.

param([string]$Source)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$dataPath = Join-Path $root 'data\oreums.json'

if ($Source) {
  Copy-Item -LiteralPath (Resolve-Path $Source) -Destination $dataPath -Force
  Write-Output "data/oreums.json 갱신: $Source"
}

$json = [IO.File]::ReadAllText($dataPath, $utf8)
$parsed = $json | ConvertFrom-Json
if (-not $parsed.oreums -or $parsed.oreums.Count -lt 1) { throw 'oreums.json에 oreums 목록이 없습니다.' }
foreach ($o in $parsed.oreums) {
  foreach ($k in 'id', 'name', 'location', 'heightM', 'summitMinutes', 'roundTrip', 'seasons', 'story') {
    if ($null -eq $o.$k) { throw "오름 '$($o.name)'에 '$k' 값이 없습니다." }
  }
}

$template = [IO.File]::ReadAllText((Join-Path $root 'scripts\app_template.html'), $utf8)
if (-not $template.Contains('/*OREUMS_JSON*/')) { throw '템플릿에 /*OREUMS_JSON*/ 자리가 없습니다.' }
# </script>가 데이터 안에 있어도 HTML이 깨지지 않게
$safe = $json.Trim().Replace('</', '<\/')
$tag = '<script id="oreum-data" type="application/json">/*OREUMS_JSON*/</script>'
if (-not $template.Contains($tag)) { throw '템플릿의 oreum-data 스크립트 줄을 찾지 못했습니다.' }
# 데이터 자리 표시는 이 한 줄만 바꿉니다 (코드 안에 같은 글자가 있어도 깨지지 않게)
$out = $template.Replace($tag, $tag.Replace('/*OREUMS_JSON*/', $safe))

# AI에게 보낼 고정 지시(prompts/recommend-prompt.md, 추천 3곳 고르기용)를 넣습니다. "---" 줄 아래만 보냅니다.
# (prompts/system-prompt.md 는 "오름 도우미" 대화창용이라 앱에 넣지 않고, 서버 쪽 AI가 읽습니다.)
$promptPath = Join-Path $root 'prompts\recommend-prompt.md'
$promptTag = '<script id="ai-system-prompt" type="text/plain">/*AI_PROMPT*/</script>'
if (-not $out.Contains($promptTag)) { throw '템플릿의 ai-system-prompt 스크립트 줄을 찾지 못했습니다.' }
$promptText = ''
if (Test-Path -LiteralPath $promptPath) {
  $md = [IO.File]::ReadAllText($promptPath, $utf8) -replace "`r`n", "`n"
  $cut = $md.IndexOf("`n---`n")
  $promptText = if ($cut -ge 0) { $md.Substring($cut + 5).Trim() } else { $md.Trim() }
}
$out = $out.Replace($promptTag, $promptTag.Replace('/*AI_PROMPT*/', $promptText.Replace('</', '<\/')))

[IO.File]::WriteAllText((Join-Path $root 'index.html'), $out, $utf8)
Write-Output "index.html 생성 완료: 오름 $($parsed.oreums.Count)곳"
