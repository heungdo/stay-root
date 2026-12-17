# 여행 취향 테스트 데이터를 만듭니다.
#   google-form/fake_responses_50.csv (가상 설문 응답)에서 손님 유형별로 답을 고른 비율을 계산하고,
#   data/stay-root.json 의 숙소 정보로 '걱정에 대한 답'을 채워
#   - data/taste-test.json 으로 저장하고
#   - stay.html 의 <script type="application/json" id="tasteData"> 안에 넣습니다.
# 사용법 (저장소 맨 위 폴더에서): powershell -ExecutionPolicy Bypass -File scripts/build_taste_test.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$csvPath = Join-Path $root 'google-form\fake_responses_50.csv'
$rows = @(Import-Csv -Path $csvPath -Encoding UTF8)
$stay = ([IO.File]::ReadAllText((Join-Path $root 'data\stay-root.json'), $utf8) | ConvertFrom-Json).stay
$N = $rows.Count
if ($N -lt 10) { throw "설문 응답이 너무 적어요: $N 명" }

# ---------- 질문 (value = 설문 CSV에 적힌 답 그대로) ----------
function Opt($label, $value, $icon) { [ordered]@{ label = $label; value = $value; icon = $icon } }
$questions = @(
  [ordered]@{ id = 'q12'; col = 'q12_companion'; multi = $false; max = 1; q = '누구와 떠나나요?'; options = @(
    (Opt '연인·배우자와' '연인·배우자' '💑'), (Opt '부모님과' '부모님과 함께' '👪'), (Opt '아이와' '가족 (아이 동반)' '🧒'),
    (Opt '혼자' '혼자' '🚶'), (Opt '친구와' '친구' '🙌')) },
  [ordered]@{ id = 'q13'; col = 'q13_experiences'; multi = $true; max = 2; q = '숙소에서 가장 기대하는 순간은?'; hint = '2개까지 골라요'; options = @(
    (Opt '바다를 보며 하는 반신욕' '바다를 보며 하는 반신욕' '🛁'), (Opt '노을 시간에 맞춘 체크인' '노을 시간에 맞춘 체크인' '🌅'),
    (Opt '마당에서 보내는 저녁' '마당에서 보내는 저녁' '🪵'), (Opt '아침 산책과 조식' '아침 산책과 조식' '🥐'),
    (Opt '조용한 침실에서 깊은 잠' '깊은 잠을 위한 조용한 침실' '🌙')) },
  [ordered]@{ id = 'q3'; col = 'q3_priorities'; multi = $true; max = 2; q = '숙소를 고를 때 가장 먼저 보는 것은?'; hint = '2개까지 골라요'; options = @(
    (Opt '풍경·전망' '풍경·전망' '🌊'), (Opt '인테리어·분위기' '인테리어·분위기' '🕯️'), (Opt '가격' '가격' '💰'),
    (Opt '위치·교통' '위치·교통' '🚗'), (Opt '욕조·스파 같은 부대시설' '욕조·스파 같은 부대시설' '♨️'), (Opt '후기·평점' '후기·평점' '⭐')) },
  [ordered]@{ id = 'q14'; col = 'q14_price'; multi = $false; max = 1; q = '1박 예산은 어느 정도인가요?'; options = @(
    (Opt '15만 원 미만' '15만 원 미만' '①'), (Opt '15~25만 원' '15~25만 원' '②'), (Opt '25~35만 원' '25~35만 원' '③'), (Opt '35만 원 이상' '35만 원 이상' '④')) },
  [ordered]@{ id = 'q9'; col = 'q9_favorite_space'; multi = $false; max = 1; q = '가장 오래 머물고 싶은 공간은?'; options = @(
    (Opt '욕실·스파' '욕실·스파' '🛁'), (Opt '침실' '침실' '🛏️'), (Opt '거실·주방' '거실·주방' '🍵'), (Opt '외관·마당' '외관·마당' '🌿')) },
  [ordered]@{ id = 'q15'; col = ''; multi = $false; max = 1; q = '예약하기 전에 가장 걱정되는 것은?'; hint = '점수에는 넣지 않고, 결과에서 답해 드려요'; options = @(
    (Opt '공항에서 멀지 않을까' 'airport' '✈️'), (Opt '가격이 맞을까' 'price' '💰'), (Opt '아이·부모님과 괜찮을까' 'kids' '👪'),
    (Opt '후기가 없는 새 숙소' 'review' '📝'), (Opt '주변에 먹을 곳이 있을까' 'food' '🍽️'), (Opt '날이 흐리면 어쩌지' 'weather' '☁️')) }
)

# ---------- 손님 유형 (리포트의 그룹 4개 · 페르소나) ----------
$segments = @(
  [ordered]@{ key = 'couple'; emoji = '🌅'; name = '노을을 함께 보는 커플'; companions = @('연인·배우자')
    message = '우리의 하루가 노을로 끝나는 곳'
    lead = '관광지 대신 둘만의 조용한 저녁을 원하는 손님이에요. 분위기만큼 가격도 꼼꼼히 봐요.'
    room = 'dodam'; roomWhy = '기준 2명인 독채라 둘이 쓰기에 알맞고, 툇마루에서 노을이 보여요.'
    options = @(
      [ordered]@{ name = '노을 체크인'; why = '같은 유형 응답자가 노을 시간 체크인을 많이 기대했어요. 해 지기 40분 전에 웰컴 티를 준비해 둬요.' },
      [ordered]@{ name = '노천탕 저녁 시간'; why = '이 유형이 가장 기대한 순간이 바다를 보며 하는 반신욕이에요. 노천탕은 23시까지 써요.' })
    wish = '노을 시간 욕조 예약과 기념일 패키지 (리포트 제안, 아직 없는 기능)' },
  [ordered]@{ key = 'family'; emoji = '👨‍👩‍👧'; name = '함께 가는 가족'; companions = @('부모님과 함께', '가족 (아이 동반)')
    message = '가족 모두의 하루가 노을로 머무는 곳'
    lead = '부모님이나 아이와 함께 오는 손님이에요. 예산이 가장 넉넉하고, 노을 시간에 맞춘 도착을 가장 기대해요.'
    room = 'ikki'; roomWhy = '최대 4명까지 묵을 수 있는 독채는 이끼채뿐이에요. 요 2채와 작은 다락이 있어요.'
    options = @(
      [ordered]@{ name = '노을 체크인'; why = '이 유형의 64%가 노을 시간에 맞춘 체크인을 기대했어요. 다 함께 마당에서 노을을 볼 수 있게 맞춰 드려요.' },
      [ordered]@{ name = '조식 바구니'; why = '아침을 따로 찾지 않아도 돼요. 제주 귤·보리빵·잼·차를 전날 20시까지 신청해요.' })
    wish = '동반자별 이용 안내와 노을 시간 도착 안내 문자 (리포트 제안, 아직 없는 기능)' },
  [ordered]@{ key = 'solo'; emoji = '🌿'; name = '혼자 쉬러 오는 여행자'; companions = @('혼자')
    message = '아무것도 하지 않아도 괜찮은 곳'
    lead = '혼자 조용히 쉬러 오는 손님이에요. 풍경을 먼저 보고, 욕실·스파에서 보내는 시간을 가장 원해요.'
    room = 'dodam'; roomWhy = '혼자 또는 둘에게 맞춘 작은 독채예요. 돌담 정원이 있어 혼자여도 어색하지 않아요.'
    options = @(
      [ordered]@{ name = '조용한 시간대 노천탕'; why = '이 유형의 67%가 욕실·스파를 가장 머물고 싶은 공간으로 골랐어요. 이른 저녁이나 늦은 밤이 한적해요.' },
      [ordered]@{ name = '아침 산책 코스'; why = '마을 돌담길에서 협재·금능 해변까지 걸어서 약 40분 코스를 안내 카드에 담아 드려요.' })
    wish = '1인 요금 표시와 조용한 시간대 욕실 예약 (리포트 제안, 아직 없는 기능)' },
  [ordered]@{ key = 'friends'; emoji = '🧺'; name = '친구와 함께'; companions = @('친구')
    message = '함께 늦게까지 이야기해도 좋은 곳'
    lead = '친구와 함께 오는 손님이에요. 응답자가 적어 경향은 참고만 해 주세요.'
    room = 'ikki'; roomWhy = '퀸 침대 1개와 요 2채로 최대 4명이 묵을 수 있어요.'
    options = @(
      [ordered]@{ name = '조식 바구니'; why = '여럿이 아침을 간단히 해결하기 좋아요. 1명 1만5천 원이에요.' },
      [ordered]@{ name = '자전거 대여'; why = '숙박에 포함돼 있어요. 협재·금능 해안길을 함께 달리기 좋아요.' })
    wish = '침실·침구 구성 안내 (리포트 제안, 아직 없는 기능)' }
)

# ---------- 유형별 비율 계산 ----------
foreach ($s in $segments) {
  $rs = @($rows | Where-Object { $s.companions -contains ([string]$_.q12_companion).Trim() })
  $s.n = $rs.Count
  $s.share = [math]::Round(100 * $rs.Count / $N)
  $shares = [ordered]@{}
  foreach ($q in $questions) {
    if (-not $q.col -or $q.id -eq 'q12') { continue }
    $cnt = @{}; $answered = 0
    foreach ($r in $rs) {
      $v = [string]$r.($q.col); if (-not $v.Trim()) { continue }
      $answered++
      $vals = if ($q.multi) { $v -split ' \| ' } else { @($v) }
      foreach ($x in $vals) { $x = $x.Trim(); $cnt[$x] = 1 + [int]$cnt[$x] }
    }
    $m = [ordered]@{}
    foreach ($o in $q.options) { $m[$o.value] = if ($answered) { [math]::Round(100 * [int]$cnt[$o.value] / $answered) } else { 0 } }
    $shares[$q.id] = $m
  }
  $s.shares = $shares
}

# ---------- 걱정에 대한 답 (숙소 정보에서) ----------
$rec = @($rows | Where-Object { $_.q22_recommend -in @('꼭 추천한다', '추천하는 편이다') }).Count
$concerns = [ordered]@{
  airport = $stay.location.fromAirport + '. 주차는 ' + $stay.parking + '예요.'
  price   = $stay.price.weekday + ', ' + $stay.price.weekend + '. ' + $stay.price.extraGuest + '. (가상 예시 가격)'
  kids    = $stay.kids
  review  = "아직 후기가 없는 가상 숙소예요. 대신 컨셉을 본 설문 응답자 ${N}명 중 ${rec}명($([math]::Round(100*$rec/$N))%)이 친구에게 추천하겠다고 답했어요."
  food    = '숙소에서 걸어서 갈 수 있는 식당과 카페가 있어요. 홈페이지의 주변 지도와 노을지기에게 물어보면 동행에 맞게 골라 드려요.'
  weather = $stay.rainyDay
}

$data = [ordered]@{
  notice = '부트캠프 과제용 가상 설문 응답 기준이에요.'
  source = 'google-form/fake_responses_50.csv'
  total = $N
  rooms = [ordered]@{}
  questions = $questions
  segments = $segments
  concerns = $concerns
}
foreach ($rm in $stay.rooms) { $data.rooms[$rm.id] = [ordered]@{ name = $rm.name; guests = $rm.guests; features = $rm.features } }

$json = $data | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText((Join-Path $root 'data\taste-test.json'), $json, $utf8)

# stay.html 에 넣기
$page = Join-Path $root 'stay.html'
$html = [IO.File]::ReadAllText($page, $utf8)
$pattern = '(?s)(<script type="application/json" id="tasteData">).*?(</script>)'
if ($html -notmatch $pattern) { throw 'stay.html 에 tasteData 자리가 없어요.' }
$safe = $json.Replace('</', '<\/')
$html = [regex]::Replace($html, $pattern, { param($m) $m.Groups[1].Value + "`n" + $safe + "`n" + $m.Groups[2].Value })
[IO.File]::WriteAllText($page, $html, $utf8)

"취향 테스트 데이터 만듦: 응답 ${N}명, 질문 $($questions.Count)개"
foreach ($s in $segments) { "  $($s.name): $($s.n)명 ($($s.share)%)" }
