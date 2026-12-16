# report.html 의 내용(분석 결과 · 인사이트 · 응답자 그룹 · 페르소나)을 Word 파일 report.docx 로 만듭니다.
# 그래프 대신 결과 숫자를 표로 넣습니다.
# 순서: Edge(헤드리스)로 report.html 을 열어 페이지가 만든 내보내기 JSON(#export-json)을 읽고 → docx(OpenXML)를 직접 씁니다.
# 실행: powershell -ExecutionPolicy Bypass -File scripts\build_report_docx.ps1   (먼저 build_report.ps1 로 report.html 을 만드세요)
param(
  [string]$Html = (Join-Path $PSScriptRoot '..\report.html'),
  [string]$Out = (Join-Path $PSScriptRoot '..\report.docx')
)
$ErrorActionPreference = 'Stop'

# ---------- 1. report.html 에서 내용 읽기 ----------
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Microsoft Edge 를 찾을 수 없습니다.' }
$work = Join-Path ([IO.Path]::GetTempPath()) ('stayroot_docx_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
try {
  $dom = Join-Path $work 'dom.html'
  $url = ([Uri](Resolve-Path $Html).Path).AbsoluteUri
  Start-Process -FilePath $edge -ArgumentList '--headless=new', '--disable-gpu', "--user-data-dir=`"$work\profile`"", '--dump-dom', "`"$url`"" `
    -RedirectStandardOutput $dom -RedirectStandardError (Join-Path $work 'err.txt') -Wait -NoNewWindow
  $d = [IO.File]::ReadAllText($dom, [Text.Encoding]::UTF8)
} finally { }
$m = [regex]::Match($d, '<script type="application/json" id="export-json">(.*?)</script>', 'Singleline')
if (-not $m.Success) { throw 'report.html 에서 내보내기 데이터(#export-json)를 찾지 못했습니다.' }
$J = $m.Groups[1].Value | ConvertFrom-Json
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue

# ---------- 2. Word 문서 조각 만들기 ----------
function X([string]$s) { return [Security.SecurityElement]::Escape($s) }
$INK = '2F2925'; $MUTED = '8A7A66'; $ACCENT = 'B5633A'; $HEADFILL = 'F1E9DE'; $SOFT = 'FBEEE3'; $LINE = 'D9CFC0'
$TEXT_W = 9638   # A4 폭 11906 - 좌우 여백 1134 x 2 (twip)

function Run([string]$text, [hashtable]$o = @{}) {
  $rp = ''
  if ($o.b) { $rp += '<w:b/>' }
  if ($o.i) { $rp += '<w:i/>' }
  if ($o.color) { $rp += "<w:color w:val=""$($o.color)""/>" }
  if ($o.sz) { $rp += "<w:sz w:val=""$($o.sz)""/><w:szCs w:val=""$($o.sz)""/>" }
  if ($rp) { $rp = "<w:rPr>$rp</w:rPr>" }
  return "<w:r>$rp<w:t xml:space=""preserve"">$(X $text)</w:t></w:r>"
}
function Para([string]$runs, [hashtable]$o = @{}) {
  $pp = ''
  if ($o.style) { $pp += "<w:pStyle w:val=""$($o.style)""/>" }
  if ($o.keepNext) { $pp += '<w:keepNext/>' }
  if ($o.shade) { $pp += "<w:pBdr><w:left w:val=""single"" w:sz=""4"" w:space=""6"" w:color=""$($o.shade)""/><w:right w:val=""single"" w:sz=""4"" w:space=""6"" w:color=""$($o.shade)""/><w:top w:val=""single"" w:sz=""4"" w:space=""4"" w:color=""$($o.shade)""/><w:bottom w:val=""single"" w:sz=""4"" w:space=""4"" w:color=""$($o.shade)""/></w:pBdr><w:shd w:val=""clear"" w:color=""auto"" w:fill=""$($o.shade)""/>" }
  if ($null -ne $o.after) { $pp += "<w:spacing w:after=""$($o.after)""/>" }
  if ($o.ind) { $pp += "<w:ind w:left=""$($o.ind)"" w:hanging=""$($o.ind)""/>" }
  if ($pp) { $pp = "<w:pPr>$pp</w:pPr>" }
  return "<w:p>$pp$runs</w:p>"
}
function New-Text([string]$text, [hashtable]$o = @{}, [hashtable]$r = @{}) { return Para (Run $text $r) $o }
function New-Heading([int]$level, [string]$text) { return Para (Run $text) @{ style = "Heading$level" } }

# 표: $head = 머리글 배열(없으면 $null), $rows = 행 배열, $widths = 열 너비 비율
function Table($head, $rows, $widths, [hashtable]$o = @{}) {
  $sum = ($widths | Measure-Object -Sum).Sum
  $tw = @($widths | ForEach-Object { [int]($TEXT_W * $_ / $sum) })
  $b = "<w:tblBorders><w:top w:val=""single"" w:sz=""4"" w:color=""$LINE""/><w:left w:val=""single"" w:sz=""4"" w:color=""$LINE""/><w:bottom w:val=""single"" w:sz=""4"" w:color=""$LINE""/><w:right w:val=""single"" w:sz=""4"" w:color=""$LINE""/><w:insideH w:val=""single"" w:sz=""4"" w:color=""$LINE""/><w:insideV w:val=""single"" w:sz=""4"" w:color=""$LINE""/></w:tblBorders>"
  $x = "<w:tbl><w:tblPr><w:tblW w:w=""$TEXT_W"" w:type=""dxa""/>$b<w:tblLayout w:type=""fixed""/><w:tblCellMar><w:top w:w=""50"" w:type=""dxa""/><w:left w:w=""100"" w:type=""dxa""/><w:bottom w:w=""50"" w:type=""dxa""/><w:right w:w=""100"" w:type=""dxa""/></w:tblCellMar><w:tblLook w:val=""04A0"" w:firstRow=""1"" w:lastRow=""0"" w:firstColumn=""1"" w:lastColumn=""0"" w:noHBand=""0"" w:noVBand=""1""/></w:tblPr><w:tblGrid>"
  foreach ($w in $tw) { $x += "<w:gridCol w:w=""$w""/>" }
  $x += '</w:tblGrid>'
  $cell = {
    param($text, $w, $isHead, $col, $fill, $keep)
    $shd = if ($fill) { "<w:shd w:val=""clear"" w:color=""auto"" w:fill=""$fill""/>" } else { '' }
    $num = ($text -match '^[\d.,%]+(점|명)?$')
    $jc = if ($isHead) { '<w:jc w:val="center"/>' } elseif ($num) { '<w:jc w:val="right"/>' } else { '' }
    $ro = @{ sz = 19 }; if ($isHead -or ($o.boldFirst -and $col -eq 0)) { $ro.b = $true }
    if ($o.mutedFirst -and $col -eq 0 -and -not $isHead) { $ro.color = $MUTED }
    "<w:tc><w:tcPr><w:tcW w:w=""$w"" w:type=""dxa""/>$shd<w:vAlign w:val=""center""/></w:tcPr><w:p><w:pPr>$(if ($keep) { '<w:keepNext/>' })<w:spacing w:before=""0"" w:after=""0""/>$jc</w:pPr>$(Run ([string]$text) $ro)</w:p></w:tc>"
  }
  if ($head) {
    $x += '<w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>'
    for ($c = 0; $c -lt $head.Count; $c++) { $x += & $cell $head[$c] $tw[$c] $true $c $HEADFILL $true }
    $x += '</w:tr>'
  }
  $rowList = @($rows)
  for ($ri = 0; $ri -lt $rowList.Count; $ri++) {
    $row = $rowList[$ri]; $keep = $ri -lt $rowList.Count - 1   # 마지막 행 전까지 다음 행과 붙여서 표가 페이지에서 잘리지 않게
    $x += '<w:tr><w:trPr><w:cantSplit/></w:trPr>'
    for ($c = 0; $c -lt $tw.Count; $c++) {
      $fill = if ($o.firstFill -and $c -eq 0) { $o.firstFill } else { $null }
      $x += & $cell $(if ($c -lt @($row).Count) { @($row)[$c] } else { '' }) $tw[$c] $false $c $fill $keep
    }
    $x += '</w:tr>'
  }
  return $x + '</w:tbl>' + (Para '' @{ after = 60 })
}

# ---------- 3. 본문 ----------
$body = New-Object Text.StringBuilder
function Add([string]$s) { [void]$body.Append($s) }

Add (Para (Run $J.title) @{ style = 'Title' })
Add (New-Text $J.sub @{ after = 200 } @{ color = $MUTED })
Add (New-Text $J.notice @{ shade = $SOFT; after = 240 } @{ color = $ACCENT })

Add (New-Heading 2 '한눈에 보기')
Add (Table @('지표', '값') @($J.kpis | ForEach-Object { , @($_[0], $_[1]) }) @(3, 1) @{ mutedFirst = $true })

Add (New-Heading 2 '핵심 정리')
$k = 0
foreach ($s in $J.summary) { $k++; Add (Para ((Run "$k. $($s.head) " @{ b = $true }) + (Run $s.text)) @{ ind = 284; after = 100 }) }

# 인사이트
Add (New-Heading 1 '인사이트 5가지')
Add (New-Text $J.insightsDesc @{} @{ color = $MUTED })
foreach ($ins in $J.insights) {
  Add (New-Heading 2 "$($ins.no). $($ins.title)")
  Add (Table $null @(@('근거', $ins.evidence), @('앱 반영', $ins.app)) @(1, 6) @{ boldFirst = $true; firstFill = $HEADFILL })
}

# 응답자 그룹
Add (New-Heading 1 '응답자 그룹')
Add (New-Text $J.segmentsDesc @{} @{ color = $MUTED })
Add (Table @('그룹', '인원', '비율') @($J.segments | ForEach-Object { , @($_.name, "$($_.n)명", $_.share) }) @(4, 1, 1))
foreach ($g in $J.segments) {
  Add (New-Heading 2 "$($g.name) · $($g.share) ($($g.n)명)")
  Add (New-Text $g.lead @{ keepNext = $true })
  $rows = @($g.rows | ForEach-Object { , @($_[0], $_[1]) }) + , @('앱 기능 제안', ($g.feature -replace '^앱 기능 제안 · ', ''))
  Add (Table @('항목', '내용') $rows @(1, 4) @{ boldFirst = $true; firstFill = $HEADFILL })
  if ($g.small) { Add (New-Text "응답자가 $($g.n)명뿐이라 비율은 참고용입니다." @{} @{ color = $ACCENT; sz = 18 }) }
}
Add (New-Text $J.segmentsNote @{ shade = $SOFT } @{ sz = 18 })

# 페르소나
Add (New-Heading 1 '페르소나')
Add (New-Text $J.personasDesc @{} @{ color = $MUTED })
foreach ($p in $J.personas) {
  Add (New-Heading 2 "$($p.key) · $($p.name)")
  Add (New-Text $p.from @{ keepNext = $true } @{ color = $MUTED; sz = 18 })
  Add (Table @('항목', '내용') @($p.fields | ForEach-Object { , @($_[0], $_[1]) }) @(1, 4) @{ boldFirst = $true; firstFill = $HEADFILL })
  Add (New-Text $p.message @{ after = 80 } @{ color = $ACCENT; b = $true; sz = 24 })
  Add (New-Text $p.evidence @{ shade = 'F6F0E7' } @{ color = $MUTED; sz = 17 })
}

# 문항별 분석 결과
Add (New-Heading 1 '문항별 분석 결과')
Add (New-Text '각 문항의 결과 숫자를 표로 정리하고, 표 아래에 분석을 붙였습니다. 복수 선택 문항의 비율은 응답자 수 대비라 합이 100%를 넘습니다.' @{} @{ color = $MUTED })
foreach ($part in $J.parts) {
  Add (New-Heading 2 $part.title)
  Add (New-Text $part.desc @{ keepNext = $true } @{ color = $MUTED })
  foreach ($q in $part.qs) {
    Add (New-Heading 3 $q.title)
    Add (New-Text $q.meta @{ keepNext = $true; after = 60 } @{ color = $MUTED; sz = 17 })
    $cols = $q.table.head.Count
    $w = switch ($cols) { 3 { @(5, 1.3, 1.5) } 4 { @(2.6, 1, 0.8, 5) } 7 { @(4.2, 0.8, 0.8, 0.8, 0.8, 0.8, 1) } default { @(1) * $cols } }
    Add (Table $q.table.head @($q.table.rows | ForEach-Object { , @($_) }) $w)
    Add (Para ((Run '분석 ' @{ b = $true; color = $ACCENT }) + (Run $q.analysis)) @{ after = 200 })
  }
}
Add (New-Text $J.footer @{} @{ color = $MUTED; sz = 17 })

# ---------- 4. docx 패키지 ----------
$W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'
$document = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><w:document $W><w:body>$($body.ToString())" +
  '<w:sectPr><w:footerReference w:type="default" r:id="rId3"/><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr></w:body></w:document>'
$footer = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><w:ftr $W><w:p><w:pPr><w:jc w:val=""center""/></w:pPr>" +
  "<w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:t xml:space=""preserve"">STAY ROOT 설문 리포트 · 연습용 가상 데이터 · </w:t></w:r>" +
  "<w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:fldChar w:fldCharType=""begin""/></w:r><w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:instrText xml:space=""preserve""> PAGE </w:instrText></w:r><w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:fldChar w:fldCharType=""separate""/></w:r><w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:t>1</w:t></w:r><w:r><w:rPr><w:color w:val=""$MUTED""/><w:sz w:val=""16""/></w:rPr><w:fldChar w:fldCharType=""end""/></w:r></w:p></w:ftr>"
$font = '<w:rFonts w:ascii="맑은 고딕" w:eastAsia="맑은 고딕" w:hAnsi="맑은 고딕" w:cs="맑은 고딕"/>'
$serif = '<w:rFonts w:ascii="바탕" w:eastAsia="바탕" w:hAnsi="바탕" w:cs="바탕"/>'
$styles = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><w:styles $W>" +
  "<w:docDefaults><w:rPrDefault><w:rPr>$font<w:color w:val=""$INK""/><w:sz w:val=""20""/><w:szCs w:val=""20""/><w:lang w:val=""ko-KR"" w:eastAsia=""ko-KR""/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=""120"" w:line=""300"" w:lineRule=""auto""/></w:pPr></w:pPrDefault></w:docDefaults>" +
  '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>' +
  "<w:style w:type=""paragraph"" w:styleId=""Title""><w:name w:val=""Title""/><w:basedOn w:val=""Normal""/><w:next w:val=""Normal""/><w:qFormat/><w:pPr><w:spacing w:after=""80""/></w:pPr><w:rPr>$serif<w:sz w:val=""40""/><w:szCs w:val=""40""/></w:rPr></w:style>" +
  "<w:style w:type=""paragraph"" w:styleId=""Heading1""><w:name w:val=""heading 1""/><w:basedOn w:val=""Normal""/><w:next w:val=""Normal""/><w:qFormat/><w:pPr><w:keepNext/><w:pageBreakBefore/><w:pBdr><w:bottom w:val=""single"" w:sz=""6"" w:space=""4"" w:color=""$ACCENT""/></w:pBdr><w:spacing w:before=""0"" w:after=""160""/><w:outlineLvl w:val=""0""/></w:pPr><w:rPr>$serif<w:color w:val=""$INK""/><w:sz w:val=""32""/><w:szCs w:val=""32""/></w:rPr></w:style>" +
  "<w:style w:type=""paragraph"" w:styleId=""Heading2""><w:name w:val=""heading 2""/><w:basedOn w:val=""Normal""/><w:next w:val=""Normal""/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=""280"" w:after=""100""/><w:outlineLvl w:val=""1""/></w:pPr><w:rPr><w:b/><w:color w:val=""$ACCENT""/><w:sz w:val=""24""/><w:szCs w:val=""24""/></w:rPr></w:style>" +
  "<w:style w:type=""paragraph"" w:styleId=""Heading3""><w:name w:val=""heading 3""/><w:basedOn w:val=""Normal""/><w:next w:val=""Normal""/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=""220"" w:after=""40""/><w:outlineLvl w:val=""2""/></w:pPr><w:rPr><w:b/><w:sz w:val=""21""/><w:szCs w:val=""21""/></w:rPr></w:style>" +
  '<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/><w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/><w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>' +
  '</w:styles>'
$now = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$files = [ordered]@{
  '[Content_Types].xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/></Types>'
  '_rels/.rels' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'
  'docProps/core.xml' = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><cp:coreProperties xmlns:cp=""http://schemas.openxmlformats.org/package/2006/metadata/core-properties"" xmlns:dc=""http://purl.org/dc/elements/1.1/"" xmlns:dcterms=""http://purl.org/dc/terms/"" xmlns:xsi=""http://www.w3.org/2001/XMLSchema-instance""><dc:title>$(X $J.title)</dc:title><dcterms:created xsi:type=""dcterms:W3CDTF"">$now</dcterms:created><dcterms:modified xsi:type=""dcterms:W3CDTF"">$now</dcterms:modified></cp:coreProperties>"
  'word/_rels/document.xml.rels' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/></Relationships>'
  'word/document.xml' = $document
  'word/styles.xml' = $styles
  'word/footer1.xml' = $footer
}
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$full = [IO.Path]::GetFullPath($Out)
if (Test-Path $full) { Remove-Item $full }
$enc = New-Object Text.UTF8Encoding($false)
$zip = [IO.Compression.ZipFile]::Open($full, 'Create')
try {
  foreach ($k in $files.Keys) {
    $e = $zip.CreateEntry($k, [IO.Compression.CompressionLevel]::Optimal)
    $sw = New-Object IO.StreamWriter($e.Open(), $enc); $sw.Write($files[$k]); $sw.Close()
  }
} finally { $zip.Dispose() }
"report.docx 생성 완료: 인사이트 $($J.insights.Count)개 · 그룹 $($J.segments.Count)개 · 페르소나 $($J.personas.Count)명 · 문항 표 $(($J.parts | ForEach-Object { $_.qs.Count } | Measure-Object -Sum).Sum)개"
