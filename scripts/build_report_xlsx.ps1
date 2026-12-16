# docs/설문결과.xlsx 의 응답을 문항별로 집계해 report.xlsx 를 만듭니다.
# 문항마다 시트 하나: 집계 표 + 그 표 범위를 참조하는 Excel 차트 (숫자를 고치면 차트도 바뀜)
# 실행: powershell -ExecutionPolicy Bypass -File scripts\build_report_xlsx.ps1   (Excel 없이 파일을 직접 씀)
param(
  [string]$Xlsx = (Join-Path $PSScriptRoot '..\docs\설문결과.xlsx'),
  [string]$Out = (Join-Path $PSScriptRoot '..\report.xlsx')
)
$ErrorActionPreference = 'Stop'

# ---------- 응답 읽기 ----------
$tmp = [IO.Path]::GetTempFileName()
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'xlsx_to_json.ps1') (Resolve-Path $Xlsx) $tmp | Out-Null
$data = [IO.File]::ReadAllText($tmp, [Text.Encoding]::UTF8) | ConvertFrom-Json
Remove-Item $tmp
$HEAD = $data[0]; $ROWS = @($data[1..($data.Count - 1)]); $N = $ROWS.Count

function IsBlank($v) { return ($null -eq $v) -or ("$v".Trim() -eq '') }
function ColIndex($prefix) { for ($i = 0; $i -lt $HEAD.Count; $i++) { if ("$($HEAD[$i])".StartsWith($prefix)) { return $i } }; return -1 }
function GridCols($prefix) {
  $res = @()
  for ($i = 0; $i -lt $HEAD.Count; $i++) {
    $h = "$($HEAD[$i])"
    if ($h.StartsWith($prefix)) { $m = [regex]::Match($h, '\[(.*)\]\s*$'); $res += [pscustomobject]@{ label = $(if ($m.Success) { $m.Groups[1].Value } else { $h }); i = $i } }
  }
  return $res
}
function Answers($i) { return @($ROWS | ForEach-Object { $_[$i] } | Where-Object { -not (IsBlank $_) } | ForEach-Object { "$_".Trim() }) }
function QTitle($i) { return ("$($HEAD[$i])" -replace '\s*\[.*\]\s*$', '') }

function CountSingle($i, $order) {
  $vs = Answers $i; $m = [ordered]@{}
  foreach ($o in $order) { $m[$o] = 0 }
  foreach ($v in $vs) { if ($m.Contains($v)) { $m[$v]++ } else { $m[$v] = 1 } }
  $items = @($m.Keys | ForEach-Object { [pscustomobject]@{ label = $_; count = $m[$_] } })
  if (-not $order) { $items = @($items | Sort-Object -Property @{ Expression = 'count'; Descending = $true }) }
  return [pscustomobject]@{ n = $vs.Count; items = $items }
}
function CountMulti($i) {
  $vs = Answers $i; $m = [ordered]@{}
  foreach ($v in $vs) { foreach ($x in ($v -split ', ')) { $x = $x.Trim(); if ($x) { if ($m.Contains($x)) { $m[$x]++ } else { $m[$x] = 1 } } } }
  $items = @($m.Keys | ForEach-Object { [pscustomobject]@{ label = $_; count = $m[$_] } } | Sort-Object -Property @{ Expression = 'count'; Descending = $true })
  return [pscustomobject]@{ n = $vs.Count; items = $items }
}
function ScoreRows($prefix) {
  return @(GridCols $prefix | ForEach-Object {
    $c = $_; $vs = @(Answers $c.i | ForEach-Object { [double]$_ })
    $dist = @(1..5 | ForEach-Object { $k = $_; @($vs | Where-Object { [math]::Round($_) -eq $k }).Count })
    [pscustomobject]@{ label = $c.label; dist = $dist }
  })
}
# 주관식 묶음 (report_template.html 의 THEMES 와 같은 규칙)
function GroupText($i, $themes, $mode) {
  $vs = Answers $i
  $groups = @($themes | ForEach-Object { [pscustomobject]@{ name = $_['name']; keys = @($_['keys']); people = 0; items = [ordered]@{} } })   # $_.keys 는 해시테이블의 Keys 목록이 되므로 ['keys'] 로 읽음
  $other = [pscustomobject]@{ name = '기타'; keys = @(); people = 0; items = [ordered]@{} }
  foreach ($v in $vs) {
    if ($mode -eq 'words') {
      $words = @($v -split '[,·\s]+' | Where-Object { $_ })
      $hit = $false
      foreach ($g in $groups) {
        $matched = @($words | Where-Object { $w = $_; @($g.keys | Where-Object { $w.Contains($_) }).Count -gt 0 })
        if ($matched.Count) { $g.people++; $hit = $true; foreach ($w in $matched) { if ($g.items.Contains($w)) { $g.items[$w]++ } else { $g.items[$w] = 1 } } }
      }
      if (-not $hit) { $other.people++; $other.items[$v] = 1 + [int]$other.items[$v] }
    } else {
      $g = $groups | Where-Object { $gg = $_; @($gg.keys | Where-Object { $v.Contains($_) }).Count -gt 0 } | Select-Object -First 1
      if (-not $g) { $g = $other }
      $g.people++; if ($g.items.Contains($v)) { $g.items[$v]++ } else { $g.items[$v] = 1 }
    }
  }
  $all = @($groups + $(if ($other.people) { @($other) } else { @() }) | Where-Object { $_.people -gt 0 })
  # 같은 수일 때는 정의 순서를 유지 (안정 정렬)
  $idx = 0; $all = @($all | ForEach-Object { $_ | Add-Member -NotePropertyName ord -NotePropertyValue ($idx++) -PassThru } |
    Sort-Object -Property @{ Expression = 'people'; Descending = $true }, @{ Expression = 'ord'; Descending = $false })
  return [pscustomobject]@{ n = $vs.Count; groups = $all }
}

$T = @{
  q7  = @(@{ name = '고요·쉼·여유'; keys = @('고요','조용','쉼','편안','여유','느림','힐링','머묾') }, @{ name = '노을·석양·저녁'; keys = @('노을','석양','저녁') },
          @{ name = '제주 자연·소재'; keys = @('돌담','바다','흙냄새','자연','제주') }, @{ name = '따뜻함·감성'; keys = @('온기','따뜻','감성') }, @{ name = '뿌리'; keys = @('뿌리') })
  q11 = @(@{ name = '색감·장면이 단조롭다'; keys = @('색감','밤 장면') }, @{ name = '제주·바다와의 연결이 약하다'; keys = @('바다','현무암') },
          @{ name = '공간의 쓰임새가 안 보인다'; keys = @('사람') }, @{ name = '조명을 더 따뜻하게'; keys = @('조명') })
  q15 = @(@{ name = '위치·주변 정보가 부족하다'; keys = @('공항','주변','식당') }, @{ name = '가격·신뢰가 걱정된다'; keys = @('가격','비쌀','후기','신규') },
          @{ name = '아이 동반 정보가 없다'; keys = @('아이') }, @{ name = '흐린 날엔 노을을 못 본다'; keys = @('흐린','날씨') })
  q18 = @(@{ name = '제주 로컬 생활 정보'; keys = @('조식','레시피','산책','동네','코스') }, @{ name = '마을과 사람의 이야기'; keys = @('마을','사람','손님') },
          @{ name = '노을 시간·계절 정보'; keys = @('노을','계절') })
  q20 = @(@{ name = '구체적인 실행 계획'; keys = @('페르소나','타임라인','숏폼','실행') }, @{ name = '노을·공간 이름으로 묶은 브랜드 컨셉'; keys = @('노을','흙·줄기','이름을 붙인') },
          @{ name = '이미지 완성도'; keys = @('이미지','고급') })
  q21 = @(@{ name = '노을 장면 이미지 보완'; keys = @('노을 장면','이미지') }, @{ name = '위치·가격 정보 구체화'; keys = @('위치','가격','수익') },
          @{ name = '컨셉·상징 정리'; keys = @('컨셉','상징','한 문장') }, @{ name = '다른 숙소와의 차별점 근거'; keys = @('비교','다른 제주') })
}

# chart: col = 세로 막대, bar = 가로 막대, donut = 원형(도넛), pie = 원형
$Q = @(
  @{ q = 'Q1.';  sheet = 'Q1 연령대';         type = 'single'; chart = 'col';   order = @('20대','30대','40대','50대 이상') }
  @{ q = 'Q2.';  sheet = 'Q2 제주 숙박 경험';  type = 'single'; chart = 'col';   order = @('없다','1~2번','3번 이상','제주에 살고 있다') }
  @{ q = 'Q3.';  sheet = 'Q3 숙소 선택 기준';  type = 'multi';  chart = 'bar' }
  @{ q = 'Q4.';  sheet = 'Q4 이름 인상';       type = 'score' }
  @{ q = 'Q5.';  sheet = 'Q5 컨셉 이해';       type = 'single'; chart = 'bar';   order = @('바로 이해된다','설명을 들으면 이해된다','조금 어렵다','잘 모르겠다') }
  @{ q = 'Q6.';  sheet = 'Q6 상징 나무';       type = 'single'; chart = 'donut'; short = @{ '팽나무 (제주 마을 어귀의 큰 나무, 현재 기획안)' = '팽나무 (현재 기획안)'; '소나무 (무드보드 이미지에 나온 나무)' = '소나무 (무드보드 이미지)' } }
  @{ q = 'Q7.';  sheet = 'Q7 세 단어';         type = 'text';   mode = 'words'; themes = $T.q7 }
  @{ q = 'Q8.';  sheet = 'Q8 공간 이미지';     type = 'score' }
  @{ q = 'Q9.';  sheet = 'Q9 머물고 싶은 공간'; type = 'single'; chart = 'bar' }
  @{ q = 'Q10.'; sheet = 'Q10 보고 싶은 장면'; type = 'multi';  chart = 'bar' }
  @{ q = 'Q11.'; sheet = 'Q11 이미지 의견';    type = 'text';   mode = 'answer'; themes = $T.q11 }
  @{ q = 'Q12.'; sheet = 'Q12 동행';           type = 'single'; chart = 'donut' }
  @{ q = 'Q13.'; sheet = 'Q13 기대 경험';      type = 'multi';  chart = 'bar' }
  @{ q = 'Q14.'; sheet = 'Q14 1박 가격';       type = 'single'; chart = 'col';   order = @('15만 원 미만','15~25만 원','25~35만 원','35만 원 이상') }
  @{ q = 'Q15.'; sheet = 'Q15 망설이는 이유';  type = 'text';   mode = 'answer'; themes = $T.q15 }
  @{ q = 'Q16.'; sheet = 'Q16 결과물 도움';    type = 'score' }
  @{ q = 'Q17.'; sheet = 'Q17 숏폼 플랫폼';    type = 'single'; chart = 'donut' }
  @{ q = 'Q18.'; sheet = 'Q18 매거진 주제';    type = 'text';   mode = 'answer'; themes = $T.q18 }
  @{ q = 'Q19.'; sheet = 'Q19 기획서 평가';    type = 'score' }
  @{ q = 'Q20.'; sheet = 'Q20 좋았던 점';      type = 'text';   mode = 'answer'; themes = $T.q20 }
  @{ q = 'Q21.'; sheet = 'Q21 고칠 점';        type = 'text';   mode = 'answer'; themes = $T.q21 }
  @{ q = 'Q22.'; sheet = 'Q22 추천 의향';      type = 'single'; chart = 'bar';   order = @('꼭 추천한다','추천하는 편이다','잘 모르겠다','추천하지 않는다') }
)

# ---------- xlsx 파일 쓰기 (Excel 없이 OpenXML 을 직접 작성) ----------
# 차트의 데이터는 표 칸을 가리키는 참조(예: 'Q1 연령대'!$B$5:$B$8)라서, Excel 에서 숫자를 고치면 차트도 바뀝니다.
# 비율·합계·평균 칸은 수식이고, 파일을 열 때 다시 계산되도록 fullCalcOnLoad 를 켭니다.

function X([string]$s) { return [Security.SecurityElement]::Escape($s) }
function ColL([int]$c) { $s = ''; while ($c -gt 0) { $m = ($c - 1) % 26; $s = "$([char](65 + $m))$s"; $c = [int](($c - $m - 1) / 26) }; return $s }
function SheetRef($name) { return "'" + $name.Replace("'", "''") + "'" }

# 스타일 번호 (styles.xml 의 cellXfs 순서)
$ST = @{ none = 0; title = 1; note = 2; head = 3; input = 4; pct = 5; boldText = 6; mean = 7; boldPct = 8; link = 9; bigTitle = 10; text = 11; boldNum = 12; num = 13 }

function New-Sheet($name) {
  return [pscustomobject]@{ name = $name; cells = @{}; widths = @{}; charts = @(); links = @(); anchors = @() }
}
# 칸 넣기: 문자열 / 숫자 / 수식(+계산된 값)
function Set-Cell($sh, [int]$r, [int]$c, $value, [int]$style = 0, [string]$formula = $null) {
  if (-not $sh.cells.ContainsKey($r)) { $sh.cells[$r] = @{} }
  $sh.cells[$r][$c] = [pscustomobject]@{ v = $value; s = $style; f = $formula }
}
function Add-Chart($sh, $spec) { $sh.charts += , $spec }

function Get-SheetXml($sh, [bool]$selected, [int]$drawingRid) {
  $sb = New-Object Text.StringBuilder
  [void]$sb.Append('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">')
  [void]$sb.Append('<sheetViews><sheetView showGridLines="0" workbookViewId="0"' + $(if ($selected) { ' tabSelected="1"' } else { '' }) + '/></sheetViews>')
  [void]$sb.Append('<sheetFormatPr defaultRowHeight="16.5"/>')
  if ($sh.widths.Count) {
    [void]$sb.Append('<cols>')
    foreach ($c in ($sh.widths.Keys | Sort-Object)) { [void]$sb.Append("<col min=""$c"" max=""$c"" width=""$($sh.widths[$c])"" customWidth=""1""/>") }
    [void]$sb.Append('</cols>')
  }
  [void]$sb.Append('<sheetData>')
  foreach ($r in ($sh.cells.Keys | Sort-Object)) {
    [void]$sb.Append("<row r=""$r"">")
    foreach ($c in ($sh.cells[$r].Keys | Sort-Object)) {
      $cell = $sh.cells[$r][$c]; $ref = (ColL $c) + $r
      $sAttr = if ($cell.s) { " s=""$($cell.s)""" } else { '' }
      if ($cell.f) {
        $fv = if ($null -ne $cell.v) { "<v>$([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $cell.v))</v>" } else { '' }
        [void]$sb.Append("<c r=""$ref""$sAttr><f>$(X $cell.f)</f>$fv</c>")
      } elseif ($cell.v -is [string]) {
        [void]$sb.Append("<c r=""$ref""$sAttr t=""inlineStr""><is><t xml:space=""preserve"">$(X $cell.v)</t></is></c>")
      } elseif ($null -ne $cell.v) {
        [void]$sb.Append("<c r=""$ref""$sAttr><v>$([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $cell.v))</v></c>")
      } else { [void]$sb.Append("<c r=""$ref""$sAttr/>") }
    }
    [void]$sb.Append('</row>')
  }
  [void]$sb.Append('</sheetData>')
  if ($sh.links.Count) {
    [void]$sb.Append('<hyperlinks>')
    foreach ($l in $sh.links) { [void]$sb.Append("<hyperlink ref=""$($l.ref)"" location=""$(X $l.loc)"" display=""$(X $l.text)""/>") }
    [void]$sb.Append('</hyperlinks>')
  }
  [void]$sb.Append('<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>')
  if ($drawingRid) { [void]$sb.Append("<drawing r:id=""rId$drawingRid""/>") }
  [void]$sb.Append('</worksheet>')
  return $sb.ToString()
}

$NS_C = 'http://schemas.openxmlformats.org/drawingml/2006/chart'
$NS_A = 'http://schemas.openxmlformats.org/drawingml/2006/main'
function Fill($hex) { return "<c:spPr><a:solidFill><a:srgbClr val=""$hex""/></a:solidFill></c:spPr>" }
function StrCache($vals) { $s = "<c:strCache><c:ptCount val=""$($vals.Count)""/>"; for ($k = 0; $k -lt $vals.Count; $k++) { $s += "<c:pt idx=""$k""><c:v>$(X ([string]$vals[$k]))</c:v></c:pt>" }; return $s + '</c:strCache>' }
function NumCache($vals) { $s = "<c:numCache><c:formatCode>General</c:formatCode><c:ptCount val=""$($vals.Count)""/>"; for ($k = 0; $k -lt $vals.Count; $k++) { $s += "<c:pt idx=""$k""><c:v>$($vals[$k])</c:v></c:pt>" }; return $s + '</c:numCache>' }
function DLbls([bool]$val, [bool]$percent, [string]$pos = '') {
  $p = if ($pos) { "<c:dLblPos val=""$pos""/>" } else { '' }
  return "<c:dLbls><c:spPr><a:noFill/><a:ln><a:noFill/></a:ln></c:spPr><c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=""900""/></a:pPr><a:endParaRPr lang=""ko-KR""/></a:p></c:txPr>$p<c:showLegendKey val=""0""/><c:showVal val=""$([int]$val)""/><c:showCatName val=""0""/><c:showSerName val=""0""/><c:showPercent val=""$([int]$percent)""/><c:showBubbleSize val=""0""/></c:dLbls>"
}
# spec: kind(col|bar|donut|stack), title, sheet, catRange, cats, series=@(@{name; nameRef; valRange; vals; color}), colors(도넛 조각 색)
function Get-ChartXml($spec) {
  $sr = SheetRef $spec.sheet
  $serXml = ''; $k = 0
  foreach ($s in $spec.series) {
    $tx = "<c:tx><c:strRef><c:f>$(X ($sr + '!' + $s.nameRef))</c:f>$(StrCache @($s.name))</c:strRef></c:tx>"
    $cat = "<c:cat><c:strRef><c:f>$(X ($sr + '!' + $spec.catRange))</c:f>$(StrCache $spec.cats)</c:strRef></c:cat>"
    $val = "<c:val><c:numRef><c:f>$(X ($sr + '!' + $s.valRange))</c:f>$(NumCache $s.vals)</c:numRef></c:val>"
    if ($spec.kind -eq 'donut') {
      $dpts = ''; for ($p = 0; $p -lt $spec.cats.Count; $p++) { $dpts += "<c:dPt><c:idx val=""$p""/><c:bubble3D val=""0""/>$(Fill $spec.colors[$p % $spec.colors.Count])</c:dPt>" }
      $serXml += "<c:ser><c:idx val=""$k""/><c:order val=""$k""/>$tx$dpts$(DLbls $false $true)$cat$val</c:ser>"
    } else {
      $lbl = if ($spec.kind -eq 'stack') { DLbls $true $false 'ctr' } else { DLbls $true $false 'outEnd' }
      $serXml += "<c:ser><c:idx val=""$k""/><c:order val=""$k""/>$tx$(Fill $s.color)<c:invertIfNegative val=""0""/>$lbl$cat$val</c:ser>"
    }
    $k++
  }
  if ($spec.kind -eq 'donut') {
    $plot = "<c:doughnutChart><c:varyColors val=""1""/>$serXml<c:firstSliceAng val=""0""/><c:holeSize val=""55""/></c:doughnutChart>"
    $legend = '<c:legend><c:legendPos val="r"/><c:overlay val="0"/></c:legend>'
  } else {
    $dir = if ($spec.kind -eq 'col') { 'col' } else { 'bar' }
    $grp = if ($spec.kind -eq 'stack') { 'percentStacked' } else { 'clustered' }
    $ovl = if ($spec.kind -eq 'stack') { '<c:overlap val="100"/>' } else { '' }
    $orient = if ($dir -eq 'bar') { 'maxMin' } else { 'minMax' }
    $catPos = if ($dir -eq 'bar') { 'l' } else { 'b' }
    $valPos = if ($dir -eq 'bar') { 'b' } else { 'l' }
    $plot = "<c:barChart><c:barDir val=""$dir""/><c:grouping val=""$grp""/><c:varyColors val=""0""/>$serXml<c:gapWidth val=""60""/>$ovl<c:axId val=""500001""/><c:axId val=""500002""/></c:barChart>" +
      "<c:catAx><c:axId val=""500001""/><c:scaling><c:orientation val=""$orient""/></c:scaling><c:delete val=""0""/><c:axPos val=""$catPos""/><c:numFmt formatCode=""General"" sourceLinked=""0""/><c:majorTickMark val=""none""/><c:minorTickMark val=""none""/><c:tickLblPos val=""nextTo""/><c:spPr><a:ln w=""9525""><a:solidFill><a:srgbClr val=""D9CFC0""/></a:solidFill></a:ln></c:spPr><c:crossAx val=""500002""/><c:crosses val=""autoZero""/><c:auto val=""1""/><c:lblAlgn val=""ctr""/><c:lblOffset val=""100""/><c:noMultiLvlLbl val=""0""/></c:catAx>" +
      "<c:valAx><c:axId val=""500002""/><c:scaling><c:orientation val=""minMax""/></c:scaling><c:delete val=""1""/><c:axPos val=""$valPos""/><c:numFmt formatCode=""General"" sourceLinked=""1""/><c:majorTickMark val=""none""/><c:minorTickMark val=""none""/><c:tickLblPos val=""nextTo""/><c:crossAx val=""500001""/><c:crosses val=""autoZero""/><c:crossBetween val=""between""/></c:valAx>"
    $legend = if ($spec.series.Count -gt 1) { '<c:legend><c:legendPos val="b"/><c:overlay val="0"/></c:legend>' } else { '' }
  }
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
    "<c:chartSpace xmlns:c=""$NS_C"" xmlns:a=""$NS_A"" xmlns:r=""http://schemas.openxmlformats.org/officeDocument/2006/relationships""><c:roundedCorners val=""0""/>" +
    "<c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=""1200"" b=""1""/></a:pPr><a:r><a:rPr lang=""ko-KR"" sz=""1200"" b=""1""/><a:t>$(X $spec.title)</a:t></a:r></a:p></c:rich></c:tx><c:overlay val=""0""/></c:title>" +
    "<c:autoTitleDeleted val=""0""/><c:plotArea><c:layout/>$plot</c:plotArea>$legend<c:plotVisOnly val=""1""/><c:dispBlanksAs val=""gap""/></c:chart>" +
    "<c:spPr><a:solidFill><a:srgbClr val=""FFFFFF""/></a:solidFill><a:ln w=""9525""><a:solidFill><a:srgbClr val=""E5DED3""/></a:solidFill></a:ln></c:spPr>" +
    "<c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=""1000""><a:solidFill><a:srgbClr val=""2F2925""/></a:solidFill><a:latin typeface=""맑은 고딕""/><a:ea typeface=""맑은 고딕""/></a:defRPr></a:pPr><a:endParaRPr lang=""ko-KR""/></a:p></c:txPr></c:chartSpace>"
}
function Get-DrawingXml($anchor, [int]$chartNo) {
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
    "<xdr:wsDr xmlns:xdr=""http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"" xmlns:a=""$NS_A"">" +
    "<xdr:twoCellAnchor editAs=""oneCell""><xdr:from><xdr:col>$($anchor.c1)</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>$($anchor.r1)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>" +
    "<xdr:to><xdr:col>$($anchor.c2)</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>$($anchor.r2)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>" +
    "<xdr:graphicFrame macro=""""><xdr:nvGraphicFramePr><xdr:cNvPr id=""2"" name=""차트 $chartNo""/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x=""0"" y=""0""/><a:ext cx=""0"" cy=""0""/></xdr:xfrm>" +
    "<a:graphic><a:graphicData uri=""$NS_C""><c:chart xmlns:c=""$NS_C"" xmlns:r=""http://schemas.openxmlformats.org/officeDocument/2006/relationships"" r:id=""rId1""/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor></xdr:wsDr>"
}

$C_MAIN = 'B5633A'
$PALETTE = @('B5633A','D99A6C','8A7A66','C9B79C','5F6F5E','E8D8BF')
$SCORE = @('B5633A','DCA684','E7DDD0','9FB0A0','4F6B57')
$NOTE = '연습용 가상 응답 집계 · 원본: docs/설문결과.xlsx · 노란 칸의 숫자를 고치면 비율·평균과 차트가 함께 바뀝니다'
function Pct($c, $n) { if ($n) { return [math]::Round($c / $n, 6) } else { return 0 } }
function ShortTitle($t) { if ($t.Length -gt 38) { return $t.Substring(0, 37) + '…' } else { return $t } }

$sheets = @()
$toc = New-Sheet '목차'
$sheets += $toc
$sheetNo = 0
foreach ($cfg in $Q) {
  $sheetNo++
  $sh = New-Sheet $cfg.sheet
  $i = if ($cfg.type -eq 'score') { (GridCols $cfg.q)[0].i } else { ColIndex $cfg.q }
  $title = QTitle $i
  Set-Cell $sh 1 1 $title $ST.title
  Set-Cell $sh 2 1 $NOTE $ST.note
  $short = if ($cfg.short) { $cfg.short } else { @{} }
  $sr = $cfg.sheet

  if ($cfg.type -eq 'single' -or $cfg.type -eq 'multi') {
    $res = if ($cfg.type -eq 'single') { CountSingle $i $cfg.order } else { CountMulti $i }
    Set-Cell $sh 4 1 '보기' $ST.head; Set-Cell $sh 4 2 '응답 수' $ST.head
    Set-Cell $sh 4 3 $(if ($cfg.type -eq 'multi') { '응답자 대비 비율' } else { '비율' }) $ST.head
    $r = 5; $cats = @(); $vals = @()
    foreach ($it in $res.items) {
      $lab = if ($short.ContainsKey($it.label)) { $short[$it.label] } else { $it.label }
      Set-Cell $sh $r 1 $lab $ST.text; Set-Cell $sh $r 2 ([int]$it.count) $ST.input
      $cats += $lab; $vals += [int]$it.count; $r++
    }
    $last = $r - 1; $tot = $r
    if ($cfg.type -eq 'single') {
      $sum = ($vals | Measure-Object -Sum).Sum
      Set-Cell $sh $tot 1 '합계' $ST.boldText
      Set-Cell $sh $tot 2 $sum $ST.boldNum "SUM(B5:B$last)"
      Set-Cell $sh $tot 3 1 $ST.boldPct "SUM(C5:C$last)"
      $den = $sum
    } else {
      Set-Cell $sh $tot 1 '응답자 수' $ST.boldText
      Set-Cell $sh $tot 2 ([int]$res.n) $ST.input
      Set-Cell $sh ($tot + 1) 1 '여러 개를 고를 수 있어 비율 합은 100%를 넘습니다.' $ST.note
      $den = $res.n
    }
    for ($k = 5; $k -le $last; $k++) { Set-Cell $sh $k 3 (Pct $vals[$k - 5] $den) $ST.pct "IF(`$B`$$tot=0,0,B$k/`$B`$$tot)" }
    $sh.widths[1] = 34; $sh.widths[2] = 10; $sh.widths[3] = 16
    $kind = switch ($cfg.chart) { 'col' { 'col' } 'donut' { 'donut' } default { 'bar' } }
    $h = [math]::Max(16, $vals.Count * 2 + 8)
    $sh.charts = @(@{ kind = $kind; title = (ShortTitle $title); sheet = $sr; catRange = "`$A`$5:`$A`$$last"; cats = $cats; colors = $PALETTE
      series = @(@{ name = '응답 수'; nameRef = '$B$4'; valRange = "`$B`$5:`$B`$$last"; vals = $vals; color = $C_MAIN })
      anchor = @{ c1 = 4; r1 = 3; c2 = 12; r2 = 3 + $h } })
  }
  elseif ($cfg.type -eq 'score') {
    $scoreList = ScoreRows $cfg.q   # $rows 라고 쓰면 대소문자 구분이 없어 전체 응답 $ROWS 를 덮어씀
    $hdr = @('항목','1점','2점','3점','4점','5점','응답 수','평균')
    for ($k = 0; $k -lt $hdr.Count; $k++) { Set-Cell $sh 4 ($k + 1) $hdr[$k] $ST.head }
    $r = 5; $cats = @(); $cols = @(@(), @(), @(), @(), @())
    foreach ($rw in $scoreList) {
      Set-Cell $sh $r 1 $rw.label $ST.text; $cats += $rw.label
      $nn = 0; $tot = 0
      for ($k = 0; $k -lt 5; $k++) { $v = [int]$rw.dist[$k]; Set-Cell $sh $r ($k + 2) $v $ST.input; $cols[$k] += $v; $nn += $v; $tot += $v * ($k + 1) }
      Set-Cell $sh $r 7 $nn $ST.num "SUM(B$($r):F$($r))"
      Set-Cell $sh $r 8 ([math]::Round($(if ($nn) { $tot / $nn } else { 0 }), 6)) $ST.mean "IF(G$r=0,0,(B$r*1+C$r*2+D$r*3+E$r*4+F$r*5)/G$r)"
      $r++
    }
    $last = $r - 1
    Set-Cell $sh ($r + 1) 1 '1점 = 전혀 아니다, 5점 = 매우 그렇다. 평균 = (점수 × 응답 수)의 합 ÷ 응답 수' $ST.note
    $sh.widths[1] = 42; for ($k = 2; $k -le 8; $k++) { $sh.widths[$k] = 8 }
    $series = @(); for ($k = 0; $k -lt 5; $k++) { $L = ColL ($k + 2); $series += @{ name = $hdr[$k + 1]; nameRef = "`$$L`$4"; valRange = "`$$L`$5:`$$L`$$last"; vals = $cols[$k]; color = $SCORE[$k] } }
    $sh.charts = @(@{ kind = 'stack'; title = (ShortTitle $title) + ' (점수 분포)'; sheet = $sr; catRange = "`$A`$5:`$A`$$last"; cats = $cats; series = $series
      anchor = @{ c1 = 9; r1 = 3; c2 = 18; r2 = 3 + [math]::Max(16, $scoreList.Count * 3 + 8) } })
  }
  else {
    $res = GroupText $i $cfg.themes $cfg.mode
    $gs = 5; $ge = $gs + $res.groups.Count - 1; $nRow = $ge + 1
    $dh = $nRow + 3; $dFirst = $dh + 1
    Set-Cell $sh 4 1 '주제' $ST.head; Set-Cell $sh 4 2 '응답자 수' $ST.head; Set-Cell $sh 4 3 '비율' $ST.head
    Set-Cell $sh ($dh - 1) 1 $(if ($cfg.mode -eq 'words') { '주제별 단어 (한 사람이 여러 주제에 들어갈 수 있어 위 표의 응답자 수는 직접 입력값입니다)' } else { '주제별 원래 답변 (횟수를 고치면 위 표와 차트가 바뀝니다)' }) $ST.boldText
    Set-Cell $sh $dh 1 '주제' $ST.head; Set-Cell $sh $dh 2 $(if ($cfg.mode -eq 'words') { '단어' } else { '답변' }) $ST.head; Set-Cell $sh $dh 3 '횟수' $ST.head
    $dr = $dFirst
    foreach ($g in $res.groups) { foreach ($k in $g.items.Keys) { Set-Cell $sh $dr 1 $g.name $ST.text; Set-Cell $sh $dr 2 ([string]$k) $ST.text; Set-Cell $sh $dr 3 ([int]$g.items[$k]) $ST.input; $dr++ } }
    $dLast = $dr - 1
    $cats = @(); $vals = @(); $r = $gs
    foreach ($g in $res.groups) {
      Set-Cell $sh $r 1 $g.name $ST.text; $cats += $g.name; $vals += [int]$g.people
      if ($cfg.mode -eq 'words') { Set-Cell $sh $r 2 ([int]$g.people) $ST.input }
      else { Set-Cell $sh $r 2 ([int]$g.people) $ST.num "SUMIF(`$A`$$($dFirst):`$A`$$dLast,A$r,`$C`$$($dFirst):`$C`$$dLast)" }
      Set-Cell $sh $r 3 (Pct $g.people $res.n) $ST.pct "IF(`$B`$$nRow=0,0,B$r/`$B`$$nRow)"
      $r++
    }
    Set-Cell $sh $nRow 1 '답한 사람 수' $ST.boldText
    if ($cfg.mode -eq 'words') { Set-Cell $sh $nRow 2 ([int]$res.n) $ST.input }
    else { Set-Cell $sh $nRow 2 ([int]$res.n) $ST.boldNum "SUM(B$($gs):B$ge)" }
    $sh.widths[1] = 32; $sh.widths[2] = 56; $sh.widths[3] = 10
    $sh.charts = @(@{ kind = 'bar'; title = (ShortTitle $title) + ' (주제별)'; sheet = $sr; catRange = "`$A`$$($gs):`$A`$$ge"; cats = $cats
      series = @(@{ name = '응답자 수'; nameRef = '$B$4'; valRange = "`$B`$$($gs):`$B`$$ge"; vals = $vals; color = $C_MAIN })
      anchor = @{ c1 = 4; r1 = 3; c2 = 12; r2 = 3 + [math]::Max(16, $vals.Count * 2 + 8) } })
  }
  $sheets += $sh

  $tr = $sheetNo + 4
  Set-Cell $toc $tr 1 $cfg.sheet $ST.link
  $toc.links += @{ ref = "A$tr"; loc = "$(SheetRef $cfg.sheet)!A1"; text = $cfg.sheet }
  Set-Cell $toc $tr 2 $title $ST.text
}
Set-Cell $toc 1 1 'STAY ROOT 기획서 보완 설문 · 문항별 집계' $ST.bigTitle
Set-Cell $toc 2 1 "연습용 가상 응답 $N 건 (실제 응답 아님) · 원본: docs/설문결과.xlsx · 시트 이름을 누르면 이동합니다." $ST.note
Set-Cell $toc 4 1 '시트' $ST.head; Set-Cell $toc 4 2 '문항' $ST.head
$toc.widths[1] = 22; $toc.widths[2] = 90

# ---------- 패키지로 묶기 ----------
$styles = @'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="1"><numFmt numFmtId="164" formatCode="0.00"/></numFmts>
<fonts count="6">
<font><sz val="10.5"/><color rgb="FF2F2925"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
<font><b/><sz val="10.5"/><color rgb="FF2F2925"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
<font><b/><sz val="13"/><color rgb="FF2F2925"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
<font><sz val="9"/><color rgb="FF8A7A66"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
<font><u/><sz val="10.5"/><color rgb="FFB5633A"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
<font><b/><sz val="15"/><color rgb="FF2F2925"/><name val="맑은 고딕"/><family val="3"/><charset val="129"/></font>
</fonts>
<fills count="4">
<fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFF1E9DE"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFFFF4C2"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="2">
<border><left/><right/><top/><bottom/><diagonal/></border>
<border><left style="thin"><color rgb="FFD9CFC0"/></left><right style="thin"><color rgb="FFD9CFC0"/></right><top style="thin"><color rgb="FFD9CFC0"/></top><bottom style="thin"><color rgb="FFD9CFC0"/></bottom><diagonal/></border>
</borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="14">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>
<xf numFmtId="9" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="0" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>
<xf numFmtId="164" fontId="1" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="9" fontId="1" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="5" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>
'@

$files = [ordered]@{}
$ct = New-Object Text.StringBuilder
[void]$ct.Append('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>')
[void]$ct.Append('<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>')
[void]$ct.Append('<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/><Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>')
$wbSheets = ''; $wbRels = ''; $chartNo = 0
for ($s = 0; $s -lt $sheets.Count; $s++) {
  $sh = $sheets[$s]; $n = $s + 1   # 주의: PowerShell 변수는 대소문자를 구분하지 않아 $n 이 응답 수 $N 을 덮어씀 (여기서는 더 이상 쓰지 않음)
  $drawRid = 0
  if ($sh.charts.Count) {
    $chartNo++; $drawRid = 1
    $files["xl/worksheets/_rels/sheet$n.xml.rels"] = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships""><Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing"" Target=""../drawings/drawing$chartNo.xml""/></Relationships>"
    $files["xl/drawings/drawing$chartNo.xml"] = Get-DrawingXml $sh.charts[0].anchor $chartNo
    $files["xl/drawings/_rels/drawing$chartNo.xml.rels"] = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships""><Relationship Id=""rId1"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart"" Target=""../charts/chart$chartNo.xml""/></Relationships>"
    $files["xl/charts/chart$chartNo.xml"] = Get-ChartXml $sh.charts[0]
    [void]$ct.Append("<Override PartName=""/xl/drawings/drawing$chartNo.xml"" ContentType=""application/vnd.openxmlformats-officedocument.drawing+xml""/><Override PartName=""/xl/charts/chart$chartNo.xml"" ContentType=""application/vnd.openxmlformats-officedocument.drawingml.chart+xml""/>")
  }
  $files["xl/worksheets/sheet$n.xml"] = Get-SheetXml $sh ($s -eq 0) $drawRid
  [void]$ct.Append("<Override PartName=""/xl/worksheets/sheet$n.xml"" ContentType=""application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml""/>")
  $wbSheets += "<sheet name=""$(X $sh.name)"" sheetId=""$n"" r:id=""rId$n""/>"
  $wbRels += "<Relationship Id=""rId$n"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"" Target=""worksheets/sheet$n.xml""/>"
}
$stylesRid = $sheets.Count + 1
$wbRels += "<Relationship Id=""rId$stylesRid"" Type=""http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"" Target=""styles.xml""/>"
[void]$ct.Append('</Types>')
$now = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$files['[Content_Types].xml'] = $ct.ToString()
$files['_rels/.rels'] = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/></Relationships>'
$files['docProps/core.xml'] = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><cp:coreProperties xmlns:cp=""http://schemas.openxmlformats.org/package/2006/metadata/core-properties"" xmlns:dc=""http://purl.org/dc/elements/1.1/"" xmlns:dcterms=""http://purl.org/dc/terms/"" xmlns:xsi=""http://www.w3.org/2001/XMLSchema-instance""><dc:title>STAY ROOT 설문 문항별 집계</dc:title><dcterms:created xsi:type=""dcterms:W3CDTF"">$now</dcterms:created><dcterms:modified xsi:type=""dcterms:W3CDTF"">$now</dcterms:modified></cp:coreProperties>"
$files['docProps/app.xml'] = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>Microsoft Excel</Application></Properties>'
$files['xl/workbook.xml'] = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><workbook xmlns=""http://schemas.openxmlformats.org/spreadsheetml/2006/main"" xmlns:r=""http://schemas.openxmlformats.org/officeDocument/2006/relationships""><bookViews><workbookView activeTab=""0""/></bookViews><sheets>$wbSheets</sheets><calcPr calcId=""191029"" fullCalcOnLoad=""1""/></workbook>"
$files['xl/_rels/workbook.xml.rels'] = "<?xml version=""1.0"" encoding=""UTF-8"" standalone=""yes""?><Relationships xmlns=""http://schemas.openxmlformats.org/package/2006/relationships"">$wbRels</Relationships>"
$files['xl/styles.xml'] = $styles.Trim()

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$full = [IO.Path]::GetFullPath($Out)
if (Test-Path $full) { Remove-Item $full }
$enc = New-Object Text.UTF8Encoding($false)
$zip = [IO.Compression.ZipFile]::Open($full, 'Create')
try {
  foreach ($k in $files.Keys) {
    $e = $zip.CreateEntry($k, [IO.Compression.CompressionLevel]::Optimal)
    $w = New-Object IO.StreamWriter($e.Open(), $enc); $w.Write($files[$k]); $w.Close()
  }
} finally { $zip.Dispose() }
"report.xlsx 생성 완료: 시트 $($sheets.Count)개, 차트 $($chartNo)개"
