# STAY ROOT 기획발표 PPTX 생성기 (PowerPoint COM 사용, Windows PowerShell 5.1)
# 실행: powershell -ExecutionPolicy Bypass -File scripts\build_deck.ps1
param(
  [string]$OutPath = (Join-Path (Split-Path $PSScriptRoot) 'STAY_ROOT_기획발표.pptx'),
  [string]$PngDir = (Join-Path (Split-Path $PSScriptRoot) 'renders'),
  [string]$ImgDir = (Join-Path (Split-Path $PSScriptRoot) 'images\deck'),
  [string]$MaterialsImg = (Join-Path (Split-Path $PSScriptRoot) 'images\mb-5-materials.jpg'))
$ErrorActionPreference = 'Stop'
$FONT = '맑은 고딕'

function Get-Rgb([string]$hex) {
  $r = [Convert]::ToInt32($hex.Substring(0,2),16)
  $g = [Convert]::ToInt32($hex.Substring(2,2),16)
  $b = [Convert]::ToInt32($hex.Substring(4,2),16)
  return [int]($r + $g*256 + $b*65536)
}

$CHAR='2A2826'; $BROWN='7A5A43'; $LINEN='EDE6DA'; $AMBER='D9822B'; $AMBER2='F0B47A'
$BG='F6F2EC'; $WHITE='FFFFFF'; $INK='2A2826'; $MUTED='6E655D'; $SOFT='E9E0D3'; $LINEC='E6DDD0'

function Set-Font($tr, $size, $color, $bold) {
  $tr.Font.Name = $FONT; $tr.Font.NameFarEast = $FONT; $tr.Font.NameComplexScript = $FONT
  $tr.Font.Size = $size
  if ($bold) { $tr.Font.Bold = -1 } else { $tr.Font.Bold = 0 }
  $tr.Font.Fill.ForeColor.RGB = (Get-Rgb $color)
}

function Set-Txt($s, [string]$text, $size, $color, $bold=$false, $align=1, $anchor=1, $after=0) {
  $tf = $s.TextFrame2
  $tf.WordWrap = -1; $tf.AutoSize = 0
  $tf.MarginLeft = 0; $tf.MarginRight = 2; $tf.MarginTop = 0; $tf.MarginBottom = 0
  $tf.VerticalAnchor = $anchor
  $tr = $tf.TextRange
  $tr.Text = ($text -replace "`n", "`r")
  Set-Font $tr $size $color $bold
  $tr.ParagraphFormat.Alignment = $align
  $tr.ParagraphFormat.SpaceAfter = $after
  $tr.ParagraphFormat.SpaceBefore = 0
  Repair-Wrap $s
}

# PowerPoint here breaks Korean mid-word; move a split word to the next line at its preceding space.
function Repair-Wrap($s) {
  for ($iter = 0; $iter -lt 15; $iter++) {
    $tr = $s.TextFrame2.TextRange
    $n = $tr.Lines().Count
    $changed = $false
    for ($k = 1; $k -lt $n; $k++) {
      $ln = $tr.Lines($k, 1); $t = $ln.Text
      if ($t.Length -eq 0) { continue }
      $last = [int][char]$t[$t.Length - 1]
      if ($last -eq 32 -or $last -eq 13 -or $last -eq 11) { continue }
      $nx = $tr.Characters($ln.Start + $ln.Length, 1).Text
      if ($nx -eq '' -or $nx -eq ' ') { continue }
      $idx = $t.LastIndexOf(' ')
      if ($idx -lt 0) { continue }
      $tr.Characters($ln.Start + $idx, 1).Text = [string][char]11
      $changed = $true; break
    }
    if (-not $changed) { break }
  }
}

function Add-Text($sl, [string]$text, $l, $t, $w, $h, $size, $color, $bold=$false, $align=1, $anchor=1, $after=0) {
  $s = $sl.Shapes.AddTextbox(1, $l, $t, $w, $h)
  Set-Txt $s $text $size $color $bold $align $anchor $after
  $s.Left = [single]$l; $s.Top = [single]$t; $s.Width = [single]$w; $s.Height = [single]$h
  return $s
}

function Add-Box($sl, $type, $l, $t, $w, $h, $fill, $line=$null, $radius=0.07) {
  $s = $sl.Shapes.AddShape($type, $l, $t, $w, $h)
  if ($fill) { $s.Fill.Visible = -1; $s.Fill.Solid(); $s.Fill.ForeColor.RGB = (Get-Rgb $fill) } else { $s.Fill.Visible = 0 }
  if ($line) { $s.Line.Visible = -1; $s.Line.ForeColor.RGB = (Get-Rgb $line); $s.Line.Weight = 1 } else { $s.Line.Visible = 0 }
  $s.Shadow.Visible = 0
  if ($type -eq 5) { try { $s.Adjustments.Item(1) = $radius } catch {} }
  return $s
}

function Add-Label($sl, $type, $l, $t, $w, $h, $fill, [string]$text, $size, $color, $bold=$true) {
  $s = Add-Box $sl $type $l $t $w $h $fill
  Set-Txt $s $text $size $color $bold 2 3
  return $s
}

function Set-Para($s, $i, $size, $color, $bold) {
  $p = $s.TextFrame2.TextRange.Paragraphs($i, 1)
  Set-Font $p $size $color $bold
}

function Add-HLine($sl, $x1, $y1, $x2, $y2, $color, $weight=1) {
  $ln = $sl.Shapes.AddLine($x1, $y1, $x2, $y2)
  $ln.Line.ForeColor.RGB = (Get-Rgb $color); $ln.Line.Weight = $weight
  return $ln
}

function New-Slide($bg) {
  $sl = $pres.Slides.Add($pres.Slides.Count + 1, 12)
  $sl.FollowMasterBackground = 0
  $sl.Background.Fill.Solid()
  $sl.Background.Fill.ForeColor.RGB = (Get-Rgb $bg)
  return $sl
}

function Add-Header($sl, [string]$label, [string]$title) {
  $null = Add-Box $sl 9 48 40 11 11 $AMBER
  $null = Add-Text $sl $label 66 34 700 22 12 $AMBER $true 1 3
  $null = Add-Text $sl $title 48 60 864 44 28 $INK $true 1 3
  $null = Add-Text $sl ("STAY ROOT  |  {0:D2}" -f $sl.SlideIndex) 712 508 200 18 10 $MUTED $false 3 3
}

function Set-Notes($sl, [string]$text) {
  $sl.NotesPage.Shapes.Placeholders(2).TextFrame.TextRange.Text = $text
}

function Add-SunsetScene($sl) {
  $null = Add-Box $sl 9 640 150 240 240 $AMBER
  $sea = Add-Box $sl 1 0 330 960 210 '33302D'
  $widths = @(150, 110, 70)
  for ($i = 0; $i -lt 3; $i++) {
    $w = $widths[$i]
    $r = Add-Box $sl 5 (760 - $w/2) (352 + $i*20) $w 6 $AMBER $null 0.5
    $r.Fill.Transparency = 0.35 + $i*0.2
  }
}

$app = New-Object -ComObject PowerPoint.Application
$pres = $app.Presentations.Add(0)
$pres.PageSetup.SlideWidth = 960
$pres.PageSetup.SlideHeight = 540

# 1. Cover
$s = New-Slide $CHAR
Add-SunsetScene $s
$null = Add-Text $s '제주 서쪽 바다 앞 독채 스테이 · 브랜드 & AI 홍보 콘텐츠 기획' 48 112 580 22 13 'C9BFB3'
$null = Add-Text $s 'STAY ROOT' 48 138 580 70 54 $LINEN $true
$null = Add-Text $s '노을이 머무는 집' 48 212 580 40 26 $AMBER $true
$null = Add-Text $s '일상의 소음을 끄고, 나의 뿌리와 노을을 마주하는 시간' 48 360 580 28 16 $LINEN
$null = Add-Text $s "제주 콘텐츠 AI 부트캠프 3기 · 자율 주제 프로젝트`n2026.12.14" 48 462 580 40 12 'B5AA9D' $false 1 1 2
Set-Notes $s '제주 서쪽 바다 앞에 뿌리내린 가상의 독채 숙소 STAY ROOT를 AI로 기획하고 홍보 콘텐츠까지 만든 프로젝트입니다.'

# 2. Contents
$s = New-Slide $BG
Add-Header $s 'CONTENTS' '목차'
$toc = @('프로젝트 개요','브랜드 아이덴티티','타깃 페르소나','공간 구성 및 조닝','시그니처 경험','AI 홍보 콘텐츠 구성','AI 이미지·영상 프롬프트','카드뉴스 구성','제작 단계','기대 효과와 발표 포인트')
$sub = @('배경 · 목표','기본 정보 · 컨셉 결합 · 톤앤매너 · 무드보드','주요 타깃 · 페르소나 비교','구역별 조닝 · 원안 대비 변경점','STAY ROOT의 하루 · 기념일 옵션','결과물 구성 · 제작 원칙','공통 스타일 · 장면별 프롬프트 · 숏폼','장별 구성 · 디자인 규칙','단계별 진행 · 열린 질문','핵심 메시지 · 발표 포인트')
for ($i = 0; $i -lt 10; $i++) {
  $col = [math]::Floor($i / 5); $row = $i % 5
  $x = 48 + $col*444; $y = 124 + $row*74
  $null = Add-Box $s 5 $x $y 420 62 $WHITE
  $fill = $AMBER; if ($i -ge 5) { $fill = $BROWN }
  $null = Add-Label $s 9 ($x+16) ($y+14) 34 34 $fill ([string]($i+1)) 14 $WHITE
  $t = Add-Text $s ($toc[$i] + "`n" + $sub[$i]) ($x+66) $y 340 62 16 $INK $true 1 3 2
  Set-Para $t 2 11 $MUTED $false
}
Set-Notes $s '기획 개요와 브랜드, 타깃, 공간과 경험을 먼저 설명하고, 뒤에서 AI 콘텐츠 제작 계획과 일정, 기대 효과를 다룹니다.'

# 3. Overview
$s = New-Slide $BG
Add-Header $s '01 · 프로젝트 개요' '건물 없이, AI로 숙소 브랜드 하나를 완성합니다'
$null = Add-Text $s '1.1 배경' 48 122 300 24 15 $BROWN $true 1 3
$bgItems = @(
  '오션뷰 감성숙소는 많지만, 비슷한 화이트 톤 인테리어와 사진으로 차별점이 약합니다.',
  '2030 여행자는 보여주기보다 쉼과 나다움을 찾습니다. 디지털 디톡스와 사색형 스테이가 그 예입니다.',
  'AI 이미지·영상 도구로 건물 없이도 공간과 분위기, 홍보 콘텐츠까지 만들 수 있습니다.')
for ($i = 0; $i -lt 3; $i++) {
  $y = 156 + $i*100
  $null = Add-Box $s 5 48 $y 500 88 $WHITE
  $null = Add-Text $s ('0' + ($i+1)) 68 $y 44 88 22 $AMBER $true 1 3
  $null = Add-Text $s $bgItems[$i] 120 $y 408 88 14 $INK $false 1 3
}
$null = Add-Box $s 5 580 122 332 322 $CHAR
$null = Add-Text $s '1.2 목표' 604 142 284 24 15 $AMBER $true 1 3
$goals = @('뿌리(ROOT)와 노을을 결합한 감성숙소 브랜드를 완성합니다.','AI로 공간 이미지, 노을 숏폼, 카드뉴스, 매거진을 제작합니다.','기획부터 콘텐츠까지 하나의 브랜드 스토리로 발표합니다.')
for ($i = 0; $i -lt 3; $i++) {
  $y = 188 + $i*84
  $null = Add-Label $s 9 604 $y 30 30 $AMBER ([string]($i+1)) 13 $CHAR
  $null = Add-Text $s $goals[$i] 648 ($y-4) 244 66 14 $LINEN
}
Set-Notes $s '제주 오션뷰 숙소는 많지만 서로 비슷합니다. 2030 여행자의 쉼 중심 여행 흐름과 AI 시각화 도구를 결합해, 실제 건물 없이 브랜드와 홍보 콘텐츠를 완성하는 것이 목표입니다.'

# 4. Brand basics
$s = New-Slide $BG
Add-Header $s '02 · 브랜드 아이덴티티' '뿌리처럼 고요하게, 노을처럼 따뜻하게'
$cards = @(
  @('숙소명','STAY ROOT (스테이 루트)',17,$true),
  @('서브 네임','노을이 머무는 집',17,$true),
  @('숙소 형태',"현무암 돌담 독채`n1동 1팀 프라이빗",15,$true),
  @('슬로건','일상의 소음을 끄고, 나의 뿌리와 노을을 마주하는 시간',14,$false),
  @('위치 설정','제주 서쪽 바닷가 협재·금능 일대, 비양도가 보이는 가상 부지',14,$false),
  @('핵심 가치','본질로의 회귀 · 땅의 에너지 · 고요한 뿌리내림 · 하루의 끝을 여는 노을',14,$false))
for ($i = 0; $i -lt 6; $i++) {
  $col = $i % 3; $row = [math]::Floor($i / 3)
  $x = 48 + $col*296; $y = 122 + $row*120
  $null = Add-Box $s 5 $x $y 272 106 $WHITE
  $null = Add-Text $s $cards[$i][0] ($x+20) ($y+16) 232 18 11 $AMBER $true
  $null = Add-Text $s $cards[$i][1] ($x+20) ($y+38) 232 58 $cards[$i][2] $INK $cards[$i][3]
}
$null = Add-Box $s 5 48 372 864 96 $CHAR
$null = Add-Box $s 9 74 406 28 28 $AMBER
$null = Add-Text $s "STAY ROOT는 ‘뿌리처럼 고요하게 머물고, 노을처럼 따뜻하게 마무리하는 하루’를 약속하는 서쪽 바다 앞 독채 스테이입니다." 124 372 764 96 17 $LINEN $false 1 3
Set-Notes $s '숙소명은 STAY ROOT, 서브 네임은 노을이 머무는 집입니다. 협재·금능 일대 비양도가 보이는 가상 부지에 1동 1팀 독채로 설정했습니다.'

# 5. Concept fusion
$s = New-Slide $BG
Add-Header $s '02 · 브랜드 아이덴티티' '안으로 가라앉고, 밖으로 열리는 하루'
$null = Add-Box $s 5 48 122 420 252 '4A3A2E'
$null = Add-Text $s 'ROOT · 안으로' 76 148 364 32 22 $LINEN $true
$null = Add-Text $s "흙미장 벽, 통원목, 현무암, 동굴형 침실.`n낮고 어두운 공간이 몸과 마음을 가라앉힙니다." 76 196 364 150 16 'E6DCCD' $false 1 1 8
$null = Add-Box $s 5 492 122 420 252 $AMBER
$null = Add-Text $s '노을 · 밖으로' 520 148 364 32 22 $CHAR $true
$null = Add-Text $s "서쪽으로 난 통창과 반노천 욕조.`n하루의 끝에 바다와 노을을 향해 열립니다." 520 196 364 150 16 $CHAR $false 1 1 8
$null = Add-Label $s 9 456 224 48 48 $WHITE '+' 24 $AMBER
$null = Add-Box $s 5 48 394 864 80 $WHITE
$null = Add-Text $s '스토리' 74 394 80 80 15 $AMBER $true 1 3
$null = Add-Text $s '낮 동안 땅에 뿌리를 내리고, 해 질 녘 노을로 하루를 마무리하는 흐름이 숙소의 모든 콘텐츠를 관통합니다.' 156 394 730 80 15 $INK $false 1 3
Set-Notes $s 'ROOT 컨셉은 안으로 가라앉는 공간, 노을은 밖으로 열리는 순간입니다. 이 두 가지를 하루의 흐름으로 이은 것이 이 숙소의 스토리입니다.'

# 6. Tone & manner
$s = New-Slide $BG
Add-Header $s '02 · 브랜드 아이덴티티' '어둡고 낮은 공간, 주인공은 해 질 녘 빛'
$sw = @(@('2A2826','현무암 차콜','메인 · #2A2826'),@('7A5A43','흙 브라운','보조 · #7A5A43'),@('EDE6DA','리넨 베이지','글자 · 여백 · #EDE6DA'),@('D9822B','노을 앰버','포인트 · #D9822B'))
for ($i = 0; $i -lt 4; $i++) {
  $x = 48 + $i*222
  $line = $null; if ($i -eq 2) { $line = 'D3C8B8' }
  $null = Add-Box $s 5 $x 122 198 150 $sw[$i][0] $line
  $null = Add-Text $s $sw[$i][1] $x 284 198 24 16 $INK $true
  $null = Add-Text $s $sw[$i][2] $x 308 198 20 12 $MUTED
}
$tm = @(@('조명','로우 키 간접 조명, 해 질 녘 자연광을 주인공으로'),@('말투','짧고 조용한 문장, 감탄보다 여백'))
for ($i = 0; $i -lt 2; $i++) {
  $x = 48 + $i*444
  $null = Add-Box $s 5 $x 350 420 110 $WHITE
  $null = Add-Text $s $tm[$i][0] ($x+24) 368 372 24 15 $AMBER $true
  $null = Add-Text $s $tm[$i][1] ($x+24) 398 372 50 16 $INK
}
Set-Notes $s '현무암 차콜을 메인으로, 흙 브라운과 리넨 베이지를 보조로 쓰고, 노을 앰버는 포인트로만 씁니다.'

# 6b. Moodboard
$photos = @('mb-1-yard','mb-2-living','mb-3-bedroom','mb-4-bath')
if ($ImgDir) {
  $s = New-Slide $BG
  Add-Header $s '02 · 브랜드 아이덴티티 · 무드보드' '흙과 돌, 나무로 짓고 빛은 낮게'
  $scenes4 = @(
    @('마당','현무암 돌담, 이끼 정원, 상징 고목'),
    @('거실','흙미장 벽, 통원목 좌탁, 좌식 다도'),
    @('침실','리넨 침구, 저상형 원목 침대, 간접 조명'),
    @('욕실','현무암 조적 반노천 욕조, 정원 뷰'))
  for ($i = 0; $i -lt 4; $i++) {
    $x = 48 + $i*220
    $null = $s.Shapes.AddPicture((Join-Path $ImgDir ($photos[$i] + '.jpg')), 0, -1, $x, 118, 204, 170)
    $null = Add-Text $s $scenes4[$i][0] $x 298 204 22 15 $AMBER $true
    $null = Add-Text $s $scenes4[$i][1] $x 322 204 36 12 $INK
  }
  if ($MaterialsImg) { $null = $s.Shapes.AddPicture($MaterialsImg, 0, -1, 48, 370, 500, 117) }
  $null = Add-Text $s '자재 팔레트: 현무암 · 고재 오크 · 흙미장 · 무표백 리넨 · 우엉 뿌리 · 인센스' 48 490 520 16 10 $MUTED
  $null = Add-Box $s 5 572 370 340 117 'F7E3CC'
  $null = Add-Text $s '보완할 점' 592 384 300 22 14 $AMBER $true
  $null = Add-Text $s '아직 노을과 바다 장면이 없습니다. 욕실 오션뷰(7.6)와 노을 테라스(7.7) 컷을 더해 ROOT와 노을의 두 축을 맞춥니다.' 592 410 300 70 13 $INK
  Set-Notes $s '무드보드는 ROOT 쪽 물성을 보여줍니다. 현무암, 고재 오크, 흙미장, 리넨으로 공간의 바탕을 정했고, 다음 단계에서 노을과 바다 장면을 더합니다.'
}

# 7. Personas
$s = New-Slide $BG
Add-Header $s '03 · 타깃 페르소나' '혼자 사색하는 1인, 조용히 쉬고 싶은 커플'
$labels = @('인물','여행 이유','선택 기준','원하는 순간','정보 채널','반응할 메시지')
$pA = @('29세 직장인, 번아웃 직전','알림과 업무에서 벗어나 나를 돌아보고 싶음','프라이빗함, 디지털 디톡스, 혼자여도 어색하지 않은 공간','필사 노트를 쓰다 노을을 혼자 바라보는 시간','인스타그램, 감성 매거진, 블로그 후기','“아무것도 하지 않아도 괜찮은 곳”')
$pB = @('31세·30세 커플, 연애 3주년','둘만의 조용한 기념일, 북적이는 관광지는 피하고 싶음','오션뷰·노을, 반노천 욕조, 사진에 남는 분위기','욕조에 몸을 담그고 함께 노을을 보는 저녁','인스타그램 릴스, 유튜브 쇼츠','“우리의 하루가 노을로 끝나는 곳”')
$personas = @(@('A','A · 혼자 사색하는 1인',$BROWN,$pA),@('B','B · 조용한 휴식을 원하는 커플',$AMBER,$pB))
for ($p = 0; $p -lt 2; $p++) {
  $x = 48 + $p*444; $y = 120
  $null = Add-Box $s 5 $x $y 420 364 $WHITE
  $null = Add-Label $s 9 ($x+20) ($y+16) 36 36 $personas[$p][2] $personas[$p][0] 16 $WHITE
  $null = Add-Text $s $personas[$p][1] ($x+68) ($y+16) 330 36 17 $INK $true 1 3
  $vals = $personas[$p][3]
  for ($r = 0; $r -lt 6; $r++) {
    $ry = $y + 64 + $r*49
    $null = Add-HLine $s ($x+20) $ry ($x+400) $ry $LINEC
    $null = Add-Text $s $labels[$r] ($x+20) $ry 92 49 12 $MUTED $true 1 3
    $vc = $INK; $vb = $false; if ($r -eq 5) { $vc = $AMBER; $vb = $true }
    $null = Add-Text $s $vals[$r] ($x+118) $ry 282 49 14 $vc $vb 1 3
  }
}
Set-Notes $s '두 페르소나 모두 꼭 다시 오고 싶은 숙소를 찾습니다. 혼자 온 사람에게는 고요함을, 커플에게는 노을을 함께 보는 저녁을 약속합니다.'

# 8. Zoning
$s = New-Slide $BG
Add-Header $s '04 · 공간 구성 및 조닝' '들어갈수록 깊어지고, 끝에서 노을로 열립니다'
$zones = @(
  @('01  흙 Soil','입구 · 마당','현무암 돌담, 이끼 정원, 상징 고목(팽나무)','돌담 너머로 비치는 해 질 녘 역광','C9B8A3',$INK),
  @('02  줄기 Stem','거실 · 주방','흙미장 벽, 통원목 테이블, 좌식 가구, 다도 세트','서쪽 통창 앞 다도석, 벽에 번지는 노을빛','9C8066',$WHITE),
  @('03  심연 Deep','침실','동굴형 구조, 저상형 원목 침대, 리넨 침구, 암막','노을 대신 깊은 어둠, 숙면과 고립','2A2826',$LINEN),
  @('04  샘 Spring','욕실 · 스파','현무암 조적 반노천 욕조, 우드·흙 내음 어메니티','욕조에서 바다와 노을을 정면으로','4E5F66',$WHITE),
  @('05  빛 Glow','노을 테라스','현무암 데크, 낮은 벤치, 담요와 랜턴','비양도 위로 지는 해를 보는 메인 장소','D9822B',$CHAR))
for ($i = 0; $i -lt 5; $i++) {
  $x = 48 + $i*175.5; $z = $zones[$i]
  $null = Add-Box $s 5 $x 122 162 224 $z[4]
  $null = Add-Text $s $z[0] ($x+16) 138 132 20 12 $z[5] $true
  $null = Add-Text $s $z[1] ($x+16) 162 132 30 18 $z[5] $true
  $null = Add-Text $s $z[2] ($x+16) 204 132 130 14 $z[5]
  $null = Add-Box $s 5 $x 358 162 80 $WHITE
  $null = Add-Text $s '노을 포인트' ($x+12) 368 138 16 11 $AMBER $true
  $null = Add-Text $s $z[3] ($x+12) 388 138 46 12 $INK
}
$null = Add-Text $s '노을 테라스는 ROOT 원안에 없던 공간으로, 두 컨셉을 잇기 위해 더했습니다. 상징 고목은 원안의 배롱나무·소나무 대신 제주 마을 어귀의 팽나무로 제안합니다.' 48 452 864 36 11 $MUTED
Set-Notes $s '입구에서 침실까지는 땅속으로 들어가듯 점점 어둡고 낮아지고, 욕실과 테라스에서 서쪽 바다와 노을을 향해 열립니다.'

# 9. Signature day
$s = New-Slide $BG
Add-Header $s '05 · 시그니처 경험' '체크인부터 아침까지, 노을이 클라이맥스인 하루'
$null = Add-HLine $s 72 212 888 212 'CDBFAE' 2
$day = @(
  @('15:00','뿌리 웰컴 티','우엉·둥굴레·칡 블렌딩 티와 시더우드 인센스'),
  @('16:00','디지털 디톡스','폰은 원목 상자에, 필사 노트와 만년필, LP와 함께'),
  @('17:30','노을 준비','테라스에 담요·랜턴·차, 일몰 시각 안내 카드'),
  @('일몰 시각','노을 의식','테라스나 반노천 욕조에서 비양도 너머 일몰'),
  @('20:00','심연의 밤','간접 조명만 남긴 동굴형 침실에서 깊은 잠'),
  @('08:00','조식 바구니','뿌리채소 수프와 사워도우를 문 앞으로'))
for ($i = 0; $i -lt 6; $i++) {
  $cx = 48 + $i*144 + 72; $d = $day[$i]
  $null = Add-Text $s $d[0] ($cx-68) 152 136 24 14 $AMBER $true 2 3
  if ($i -eq 3) {
    $g = Add-Box $s 9 ($cx-26) 186 52 52 $AMBER2
    $g.Fill.Transparency = 0.45
    $null = Add-Box $s 9 ($cx-16) 196 32 32 $AMBER
  } else {
    $null = Add-Box $s 9 ($cx-9) 203 18 18 $BROWN
  }
  $null = Add-Text $s $d[1] ($cx-68) 250 136 26 15 $INK $true 2 3
  $null = Add-Text $s $d[2] ($cx-64) 282 128 100 13 $MUTED $false 2 1
}
$null = Add-Box $s 5 48 408 864 72 $WHITE
$null = Add-Label $s 5 70 427 112 34 $AMBER '기념일 옵션' 13 $WHITE
$null = Add-Text $s '커플 투숙객에게는 노을 시간 와인 페어링과 폴라로이드 촬영을 더할 수 있습니다.' 200 408 690 72 15 $INK $false 1 3
Set-Notes $s '뿌리를 내리는 오후와 노을로 마무리하는 저녁이 하나의 흐름으로 이어집니다. 일몰 시각의 노을 의식이 이 숙소 하루의 클라이맥스입니다.'

# 10. Deliverables
$s = New-Slide $BG
Add-Header $s '06 · AI 홍보 콘텐츠 구성' '하나의 무드보드에서 다섯 가지 결과물'
$del = @(
  @('1식','브랜드 키트','로고, 컬러 팔레트, 폰트, 어메니티 패키지 시안','이미지 생성 AI'),
  @('10~15장','공간 이미지','다섯 구역별 2~3장','이미지 생성 AI'),
  @('15~30초','노을 숏폼 영상','뿌리에서 노을까지 숙소의 하루를 담은 세로 영상','영상 AI + 편집'),
  @('7장','카드뉴스','인스타그램용 숙소 소개','이미지 + 텍스트 AI'),
  @('8~12쪽','감성 매거진 1호','숙소 이야기, 공간 화보, 서쪽 노을 명소 가이드','텍스트 AI + 편집'))
for ($i = 0; $i -lt 5; $i++) {
  $x = 48 + $i*175.5; $d = $del[$i]
  $null = Add-Box $s 5 $x 122 162 232 $WHITE
  $null = Add-Text $s $d[0] ($x+16) 138 132 38 26 $AMBER $true
  $null = Add-Text $s $d[1] ($x+16) 184 132 26 16 $INK $true
  $null = Add-Text $s $d[2] ($x+16) 214 132 90 13 $INK
  $null = Add-Label $s 5 ($x+16) 310 130 28 $SOFT $d[3] 11 $BROWN
}
$null = Add-Text $s '6.2 제작 원칙' 48 372 300 24 15 $BROWN $true 1 3
$pr = @('모든 이미지는 같은 프롬프트 스타일(자재, 컬러, 조명, 렌즈 감)로 일관성 유지','가상 숙소임을 발표와 콘텐츠에 밝혀 실제 숙소로 오해되지 않게 함','사용할 AI 도구는 부트캠프 제공 목록을 보고 확정')
for ($i = 0; $i -lt 3; $i++) {
  $x = 48 + $i*292
  $null = Add-Box $s 5 $x 404 280 74 $WHITE
  $null = Add-Text $s ([string]($i+1)) ($x+16) 404 20 74 18 $AMBER $true 1 3
  $null = Add-Text $s $pr[$i] ($x+42) 404 224 74 13 $INK $false 1 3
}
Set-Notes $s '모든 결과물은 같은 무드보드와 컬러에서 출발해 하나의 브랜드처럼 보이게 만듭니다.'

# 11. Prompt style
$s = New-Slide $BG
Add-Header $s '07 · AI 이미지·영상 프롬프트' '공통 스타일을 고정해 모든 컷의 톤을 맞춥니다'
$null = Add-Box $s 5 48 122 500 224 $CHAR
$null = Add-Text $s '7.1 공통 스타일 · 모든 프롬프트 끝에 붙이기' 72 140 452 20 13 $AMBER $true
$null = Add-Text $s 'Jeju Island stay, black porous volcanic basalt, aged reclaimed oak, hand-troweled clay plaster walls, raw unbleached linen, earthy muted palette of charcoal, clay brown and linen beige with warm amber accents, low-key warm lighting, quiet and minimal, wabi-sabi, architectural interior photography, 35mm lens, photorealistic, high detail' 72 172 452 164 13 'E6DCCD'
$null = Add-Box $s 5 48 360 500 110 $WHITE
$null = Add-Text $s '7.2 네거티브 프롬프트' 72 376 452 20 13 $AMBER $true
$null = Add-Text $s 'text, letters, labels, logo, watermark, white glossy hotel interior, neon, plastic, chrome, clutter, oversaturated colors, cartoon, distorted architecture, visible faces' 72 402 452 60 12 $INK
$ratio = @(@('4:5','인스타그램 피드 · 카드뉴스'),@('9:16','숏폼 · 릴스'),@('3:2','매거진 펼침면'))
for ($i = 0; $i -lt 3; $i++) {
  $y = 122 + $i*76
  $null = Add-Box $s 5 580 $y 332 66 $WHITE
  $null = Add-Text $s $ratio[$i][0] 600 $y 90 66 24 $AMBER $true 1 3
  $null = Add-Text $s $ratio[$i][1] 696 $y 200 66 14 $INK $false 1 3
}
$null = Add-Box $s 5 580 360 332 110 $SOFT
$null = Add-Text $s '7.10 생성 팁' 600 374 292 20 13 $BROWN $true
$tips = Add-Text $s "기준 컷부터 확정하고 노을 컷 만들기`n무드보드 사진을 스타일 참조로 지정하기`n글자·로고·자재 이름은 편집 도구에서 넣기" 600 398 300 66 12 $INK $false 1 1 3
$tips.TextFrame2.TextRange.ParagraphFormat.Bullet.Visible = -1
$tips.TextFrame2.TextRange.ParagraphFormat.Bullet.Type = 1
$tips.TextFrame2.TextRange.ParagraphFormat.Bullet.Character = 8226
$tips.TextFrame2.TextRange.ParagraphFormat.LeftIndent = 12
$tips.TextFrame2.TextRange.ParagraphFormat.FirstLineIndent = -12
Set-Notes $s '모든 프롬프트는 장면 프롬프트 뒤에 공통 스타일을 붙이고, 무드보드 사진을 이미지 레퍼런스로 함께 넣습니다. 구역마다 무드보드와 같은 낮의 기준 컷을 먼저 만들고, 같은 공간에 바다와 노을빛을 더한 노을 컷을 최종 컷으로 씁니다.'

# 12. Scene prompts
$s = New-Slide $BG
Add-Header $s '07 · AI 이미지·영상 프롬프트' '기준 컷으로 공간을 잡고, 노을 컷으로 완성합니다'
$scenes = @(
  @('7.3 외관 · 마당','C9B8A3',$INK,'돌담과 이끼 정원, 팽나무 → 담 너머 비양도 노을의 골든아워'),
  @('7.4 거실 · 주방','9C8066',$WHITE,'흙미장 벽과 통원목 좌탁 → 서쪽 통창으로 번지는 노을빛'),
  @('7.5 침실','2A2826',$LINEN,'리넨 침구와 저상형 침대 → 헤드보드 불빛만 남은 밤 컷'),
  @('7.6 욕실 · 스파','4E5F66',$WHITE,'현무암 조적 욕조와 정원 → 바다를 향한 김 오르는 욕조'),
  @('7.7 노을 테라스','D9822B',$CHAR,'벤치·담요·랜턴 풍경, 커플과 혼자 여행자의 뒷모습 컷'),
  @('7.8 경험 디테일','7A5A43',$WHITE,'뿌리 웰컴 티 플랫레이, 디지털 디톡스 키트, 문 앞의 조식 바구니'))
for ($i = 0; $i -lt 6; $i++) {
  $y = 120 + $i*58; $c = $scenes[$i]
  $null = Add-Label $s 5 48 $y 160 50 $c[1] $c[0] 14 $c[2]
  $null = Add-Box $s 5 220 $y 692 50 $WHITE
  $tx = 240
  if ($ImgDir -and $i -lt 4) {
    $null = $s.Shapes.AddPicture((Join-Path $ImgDir ($photos[$i] + '.jpg')), 0, -1, 220, $y, 60, 50)
    $tx = 296
  }
  $null = Add-Text $s $c[3] $tx $y (900 - $tx) 50 14 $INK $false 1 3
}
$null = Add-Text $s '영문 프롬프트 전문은 기획서 7장에 있습니다. 각 장면 프롬프트 뒤에 공통 스타일을 붙입니다.' 48 472 864 20 11 $MUTED
Set-Notes $s '다섯 구역과 시그니처 경험 디테일을 각각 한 장면으로 정의했습니다. 장면마다 하나의 감정만 담도록 설계했습니다.'

# 13. Short-form storyboard
$s = New-Slide $BG
Add-Header $s '07 · AI 이미지·영상 프롬프트' '15초 숏폼: 뿌리에서 노을까지'
$cuts = @(
  @('0~3초','뿌리','4A3A2E',$LINEN,'고목 뿌리에서 가지로 천천히 틸트 업'),
  @('3~7초','머무름','7A5A43',$LINEN,'찻잔 옆으로 피어오르는 인센스 연기, 흙벽 위를 지나는 빛'),
  @('7~12초','노을','D9822B',$CHAR,'김 오르는 욕조 너머, 비양도 뒤로 지는 해로 푸시 인'),
  @('12~15초','마무리','2A2826',$LINEN,'랜턴이 켜진 테라스, 마지막 화면에 로고와 슬로건 자막'))
for ($i = 0; $i -lt 4; $i++) {
  $c = $cuts[$i]; $x = 48 + $i*216 + 33; $y = 118
  $null = Add-Box $s 1 $x $y 150 267 $c[2]
  $null = Add-Text $s $c[0] ($x+14) ($y+16) 122 20 12 $c[3] $true
  $null = Add-Text $s $c[1] ($x+14) ($y+38) 122 30 20 $c[3] $true
  if ($i -eq 0) {
    $a = Add-Box $s 35 ($x+57) ($y+150) 36 90 $LINEN
    $a.Fill.Transparency = 0.55
  } elseif ($i -eq 1) {
    for ($k = 0; $k -lt 3; $k++) {
      $d = Add-Box $s 9 ($x+62 + ($k % 2)*12) ($y+210 - $k*34) (22 - $k*4) (22 - $k*4) $LINEN
      $d.Fill.Transparency = 0.3 + $k*0.2
    }
  } elseif ($i -eq 2) {
    $null = Add-Box $s 9 ($x+40) ($y+165) 70 70 'F7D3A5'
    $null = Add-Box $s 1 $x ($y+205) 150 62 'B8692A'
  } else {
    $g = Add-Box $s 9 ($x+55) ($y+180) 40 40 $AMBER2
    $g.Fill.Transparency = 0.5
    $null = Add-Box $s 9 ($x+65) ($y+190) 20 20 $AMBER
  }
  $null = Add-Text $s $c[4] (48 + $i*216 + 8) 398 200 64 13 $INK $false 2 1
}
$null = Add-Text $s '네 컷을 각각 영상 생성 AI로 만든 뒤 편집 도구에서 잇습니다. 9:16 세로, 총 15초.' 48 474 864 20 11 $MUTED
Set-Notes $s '고목의 뿌리에서 시작해 찻잔과 인센스로 머무르고, 욕조 너머 노을로 클라이맥스를 만든 뒤 랜턴과 로고로 마무리합니다.'

# 14. Card news
$s = New-Slide $BG
Add-Header $s '08 · 카드뉴스 구성' '넘길수록 밝아지는 7장의 카드뉴스'
$cn = @(
  @('표지','하루의 끝에, 뿌리를 내리는 곳','2A2826',$LINEN),
  @('공감','알림이 멈추지 않는 날들','3A3330',$LINEN),
  @('흙','돌담 안, 낡은 팽나무 한 그루','4A3D33',$LINEN),
  @('머무름','휴대폰은 상자에, 마음은 찻잔에','5A4636',$LINEN),
  @('노을','해가 지는 방향으로 난 욕조','B8692A',$LINEN),
  @('심연','빛이 사라지면, 깊은 잠','D9822B',$CHAR),
  @('마무리','혼자여도, 둘이어도','E39A4E',$CHAR))
for ($i = 0; $i -lt 7; $i++) {
  $x = 48 + $i*125.33; $c = $cn[$i]
  $null = Add-Box $s 5 $x 120 112 140 $c[2]
  $null = Add-Text $s ([string]($i+1)) ($x+12) 130 40 26 20 $c[3] $true
  $null = Add-Text $s $c[0] ($x+12) 226 90 24 13 $c[3] $true
  $null = Add-Text $s $c[1] $x 270 112 60 12 $INK $true
}
$null = Add-Text $s '8.2 디자인 규칙' 48 344 300 24 15 $BROWN $true 1 3
$rules = @('글자는 하단 3분의 1 안에, 메인 카피 1줄 + 서브 카피 1~2줄','글자색은 리넨 베이지, 강조 단어만 노을 앰버','1~4장은 어둡고 차분하게, 5장부터 노을빛이 들어옴',"마지막 장에 ‘AI로 기획한 가상 숙소’ 표기")
for ($i = 0; $i -lt 4; $i++) {
  $x = 48 + $i*219
  $null = Add-Box $s 5 $x 376 207 92 $WHITE
  $null = Add-Text $s ([string]($i+1)) ($x+14) 388 20 24 16 $AMBER $true
  $null = Add-Text $s $rules[$i] ($x+14) 414 180 48 12 $INK
}
Set-Notes $s '카드뉴스는 숙소의 하루를 따라 뿌리에서 노을로 넘어가는 순서입니다. 넘길수록 화면이 밝아지도록 배치합니다. 캡션과 해시태그는 기획서 8.3에 있습니다.'

# 15. Production steps
$s = New-Slide $BG
Add-Header $s '09 · 제작 단계' '무드보드가 모든 콘텐츠의 기준이 되는 7단계'
$steps = @(
  @('기획 확정','컨셉, 타깃, 공간, 결과물 목록 확정','C9B8A3',$INK),
  @('무드보드','레퍼런스 수집, 공통 프롬프트 작성','B39C83',$INK),
  @('브랜드 키트','로고, 컬러, 폰트, 어메니티 시안','9C8066',$WHITE),
  @('공간 이미지','다섯 구역 이미지 생성과 선별','7A5A43',$WHITE),
  @('카드뉴스 · 숏폼','고른 이미지로 카드뉴스와 영상 제작','5A4636',$WHITE),
  @('감성 매거진','숙소 이야기와 노을 명소 가이드','B8692A',$WHITE),
  @('발표 자료','배경부터 결과물까지 한 흐름으로','D9822B',$CHAR))
for ($i = 0; $i -lt 7; $i++) {
  $x = 48 + $i*122; $st = $steps[$i]
  $type = 52; if ($i -eq 0) { $type = 51 }
  $null = Add-Box $s $type $x 124 130 84 $st[2]
  $tx = $x + 32; if ($i -eq 0) { $tx = $x + 14 }
  $null = Add-Text $s ([string]($i+1) + "`n" + $st[0]) $tx 124 76 84 12 $st[3] $true 2 3
  $null = Add-Text $s $st[1] ($x+4) 222 114 70 12 $INK $false 2 1
}
$null = Add-Box $s 5 48 316 864 112 $WHITE
$null = Add-Label $s 9 72 344 48 48 $AMBER '?' 22 $WHITE
$null = Add-Text $s '9.2 열린 질문' 140 334 600 24 15 $INK $true 1 3
$null = Add-Text $s "부트캠프 발표일과 단계별 마감일을 정하면 일정표를 더합니다.`n개인 프로젝트인지 팀 프로젝트인지에 따라 역할 분담을 정합니다." 140 362 740 56 14 $INK $false 1 1 4
Set-Notes $s '제작은 기획에서 발표까지 일곱 단계입니다. 앞 단계의 무드보드와 프롬프트가 뒤 단계 모든 콘텐츠의 기준이 됩니다.'

# 16. Expected effects
$s = New-Slide $BG
Add-Header $s '10 · 기대 효과와 발표 포인트' 'AI로 건물 없이, 기획부터 홍보까지 완성한 숙소 브랜드'
$fx = @(
  @('차별화된 컨셉','흔한 오션뷰 숙소가 아니라, 뿌리의 고요함과 노을의 해방감을 하루 안에 담은 스토리'),
  @('일관된 브랜딩','같은 무드보드와 프롬프트 스타일에서 이미지, 영상, 카드뉴스, 매거진이 모두 나옵니다'),
  @('재사용 가능한 방법','같은 과정을 실제 제주 숙소의 브랜딩이나 리뉴얼 기획에도 적용할 수 있습니다'),
  @('발표 연출','노을 숏폼 영상으로 시작하고, 매거진 표지와 슬로건으로 마무리합니다'))
for ($i = 0; $i -lt 4; $i++) {
  $col = $i % 2; $row = [math]::Floor($i / 2)
  $x = 48 + $col*444; $y = 122 + $row*170
  $null = Add-Box $s 5 $x $y 420 152 $WHITE
  $fill = $AMBER; if ($i -eq 3) { $fill = $BROWN }
  $null = Add-Label $s 9 ($x+24) ($y+24) 40 40 $fill ([string]($i+1)) 16 $WHITE
  $null = Add-Text $s $fx[$i][0] ($x+80) ($y+24) 316 40 18 $INK $true 1 3
  $null = Add-Text $s $fx[$i][1] ($x+80) ($y+74) 316 66 14 $INK
}
Set-Notes $s '발표의 핵심은 AI로 건물 없이 하나의 숙소 브랜드를 기획부터 홍보까지 완성했다는 점입니다.'

# 17. Closing
$s = New-Slide $CHAR
Add-SunsetScene $s
$null = Add-Text $s '감사합니다' 48 140 580 56 40 $LINEN $true
$null = Add-Text $s "일상의 소음을 끄고,`n나의 뿌리와 노을을 마주하는 시간" 48 206 580 76 20 $AMBER $false 1 1 4
$null = Add-Text $s 'STAY ROOT · 노을이 머무는 집' 48 360 580 26 15 $LINEN $true
$null = Add-Text $s '본 숙소는 AI로 기획한 가상 숙소입니다.' 48 474 580 20 11 'B5AA9D'
Set-Notes $s '마지막은 슬로건으로 마무리합니다. 가상 숙소임을 함께 밝힙니다.'

$pres.SaveAs($OutPath, 24)
if ($PngDir) {
  New-Item -ItemType Directory -Force $PngDir | Out-Null
  Get-ChildItem $PngDir -Filter 's*.png' | Remove-Item -Force
  foreach ($sl in $pres.Slides) { $sl.Export((Join-Path $PngDir ('s{0:D2}.png' -f $sl.SlideIndex)), 'PNG', 1280, 720) }
}
$pres.Close()
"Saved $OutPath ($((Get-Item $OutPath).Length) bytes)"
