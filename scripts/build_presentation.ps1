# 발표자료(presentation.html)를 만듭니다.
# scripts/presentation_template.html의 <!--SVG:final-->, <!--SVG:userflow--> 자리에
# flow.html의 '최종안 메뉴 구조도'와 '이용 흐름도' 그림을 그대로 끼워 넣습니다.
# 사용법: 저장소 맨 위 폴더에서  powershell -File scripts/build_presentation.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false

$template = [IO.File]::ReadAllText((Join-Path $root 'scripts\presentation_template.html'), $utf8)
$flow     = [IO.File]::ReadAllText((Join-Path $root 'flow.html'), $utf8)

function Get-Svg([string]$label) {
  $m = [regex]::Match($flow, '(?s)<svg[^>]*aria-label="' + [regex]::Escape($label) + '.*?</svg>')
  if (-not $m.Success) { throw "flow.html에서 '$label' 그림을 찾지 못했습니다." }
  return $m.Value
}

$out = $template.Replace('<!--SVG:final-->', (Get-Svg '최종안')).Replace('<!--SVG:userflow-->', (Get-Svg '이용 흐름도'))
if ($out.Contains('<!--SVG:')) { throw '채우지 못한 그림 자리가 남아 있습니다.' }

$target = Join-Path $root 'presentation.html'
[IO.File]::WriteAllText($target, $out, $utf8)
$count = ([regex]::Matches($out, '<section class="slide')).Count
Write-Output "presentation.html 생성 완료: 슬라이드 $count 장"
