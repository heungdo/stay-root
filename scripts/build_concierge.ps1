# AI 컨시어지 화면(concierge.html)을 만듭니다.
#   scripts/concierge_template.html 에
#   - /*STAY_JSON*/     자리: data/stay-root.json (숙소 정보·주변 장소·자주 묻는 질문)
#   - /*SYSTEM_PROMPT*/ 자리: prompts/concierge-prompt.md 의 "---" 아래 글
#   을 넣습니다. AI 설정(concierge-config.js)은 합치지 않고 concierge.html 옆에 둡니다.
# 사용법 (저장소 맨 위 폴더에서): powershell -File scripts/build_concierge.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false

$json = [IO.File]::ReadAllText((Join-Path $root 'data\stay-root.json'), $utf8)
$data = $json | ConvertFrom-Json
if (-not $data.stay -or -not $data.places -or -not $data.faq) { throw 'stay-root.json에 stay·places·faq가 모두 있어야 합니다.' }
$ids = @{}
foreach ($p in $data.places) {
  foreach ($k in 'id', 'category', 'name', 'distance', 'tags', 'goodFor', 'oneLine') {
    if ($null -eq $p.$k) { throw "장소 '$($p.name)'에 '$k' 값이 없습니다." }
  }
  if ($p.category -ne 'food' -and $p.category -ne 'place') { throw "장소 '$($p.name)'의 category는 food 또는 place여야 합니다." }
  if ($ids.ContainsKey($p.id)) { throw "장소 id '$($p.id)'가 두 번 나옵니다." }
  $ids[$p.id] = 1
}
foreach ($c in 'food', 'place') {
  $n = @($data.places | Where-Object { $_.category -eq $c }).Count
  if ($n -lt 3) { throw "$c 장소가 3곳보다 적습니다 ($n곳)." }
}

$promptAll = [IO.File]::ReadAllText((Join-Path $root 'prompts\concierge-prompt.md'), $utf8)
$parts = $promptAll -split "(?m)^---\s*$", 2
if ($parts.Count -lt 2) { throw 'concierge-prompt.md에 "---" 선이 없습니다.' }
$prompt = $parts[1].Trim()

$tpl = [IO.File]::ReadAllText((Join-Path $root 'scripts\concierge_template.html'), $utf8)
foreach ($mark in '/*STAY_JSON*/', '/*SYSTEM_PROMPT*/') { if (-not $tpl.Contains($mark)) { throw "템플릿에 $mark 자리가 없습니다." } }
# </script> 가 데이터 안에 있으면 HTML이 깨지므로 막아 둡니다.
$safeJson = $json.Trim().Replace('</', '<\/')
$safePrompt = $prompt.Replace('</', '<\/')
$html = $tpl.Replace('/*STAY_JSON*/', $safeJson).Replace('/*SYSTEM_PROMPT*/', $safePrompt)
[IO.File]::WriteAllText((Join-Path $root 'concierge.html'), $html, $utf8)
Write-Output ("concierge.html 만듦: 맛집 {0}곳, 가 볼 곳 {1}곳, 자주 묻는 질문 {2}개" -f @($data.places | Where-Object { $_.category -eq 'food' }).Count, @($data.places | Where-Object { $_.category -eq 'place' }).Count, @($data.faq).Count)
