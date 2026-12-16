# 발표자료(presentation.html)를 만듭니다.
# scripts/presentation_template.html을 저장소 맨 위 폴더의 presentation.html로 내보냅니다.
# 사용법: 저장소 맨 위 폴더에서  powershell -File scripts/build_presentation.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false

$out = [IO.File]::ReadAllText((Join-Path $root 'scripts\presentation_template.html'), $utf8)
if ($out.Contains('<!--SVG:')) { throw '템플릿에 채우지 못한 그림 자리가 남아 있습니다.' }

$target = Join-Path $root 'presentation.html'
[IO.File]::WriteAllText($target, $out, $utf8)
$count = ([regex]::Matches($out, '<section class="slide')).Count
Write-Output "presentation.html 생성 완료: 슬라이드 $count 장"
