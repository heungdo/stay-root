# docs/설문결과.xlsx 의 응답으로 report.html 을 만듭니다.
# 이어서 리포트 상단 받기 버튼이 가리키는 report.xlsx(문항별 집계·차트)와 report.docx(Word 리포트)도 다시 만듭니다.
# 실행: powershell -ExecutionPolicy Bypass -File scripts\build_report.ps1      (report.html 만: -HtmlOnly)
param(
  [string]$Xlsx = (Join-Path $PSScriptRoot '..\docs\설문결과.xlsx'),
  [string]$Template = (Join-Path $PSScriptRoot 'report_template.html'),
  [string]$Out = (Join-Path $PSScriptRoot '..\report.html'),
  [switch]$HtmlOnly
)
$tmp = [IO.Path]::GetTempFileName()
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'xlsx_to_json.ps1') (Resolve-Path $Xlsx) $tmp
$json = [IO.File]::ReadAllText($tmp, [Text.Encoding]::UTF8).Replace('</', '<\/')
Remove-Item $tmp
$html = [IO.File]::ReadAllText((Resolve-Path $Template), [Text.Encoding]::UTF8)
$html = $html.Replace('/*__DATA__*/null', $json)
[IO.File]::WriteAllText([IO.Path]::GetFullPath($Out), $html, (New-Object Text.UTF8Encoding($false)))
"report.html 생성 완료"
if (-not $HtmlOnly) {
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build_report_xlsx.ps1') -Xlsx (Resolve-Path $Xlsx)
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build_report_docx.ps1') -Html ([IO.Path]::GetFullPath($Out))
}
