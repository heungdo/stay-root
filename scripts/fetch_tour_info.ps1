# 한국관광공사 관광정보(TourAPI)에서 제주의 행사·축제와 음식점을 받아 tour.json 으로 저장합니다.
# 홈페이지(stay.html)의 '여행 맞춤 정보'가 이 파일을 읽어요.
#   - 행사·축제: searchFestival (지금부터 열리거나 진행 중인 행사, 주소가 제주인 것만)
#   - 음식점: locationBasedList (제주 8개 지역 중심에서 반경 6km, 가까운 순)
# 인증키(공공데이터포털 '한국관광공사_국문 관광정보 서비스')는 환경 변수 TOURAPI_SERVICE_KEY 에서만 읽어요.
# GitHub Actions(.github/workflows/tour-info.yml)가 하루 한 번 실행하고, 키는 저장소 Secrets 에 둡니다.
#
# 사용법: pwsh -File scripts/fetch_tour_info.ps1 -Out site/tour.json
#         -MockDir <폴더> : festival.json / food-<지역id>.json 을 관광공사 답 대신 읽어요 (시험용)
param([string]$Out = 'tour.json', [string]$MockDir)

$ErrorActionPreference = 'Stop'
$REGIONS = @(
  @{ id = 'jeju';     name = '제주시 시내';     lat = 33.4996; lng = 126.5312 },
  @{ id = 'aewol';    name = '애월';           lat = 33.4636; lng = 126.3310 },
  @{ id = 'hallim';   name = '한림·한경';       lat = 33.3962; lng = 126.2438 },
  @{ id = 'jocheon';  name = '조천·구좌';       lat = 33.5330; lng = 126.7300 },
  @{ id = 'seongsan'; name = '성산·우도';       lat = 33.4600; lng = 126.9300 },
  @{ id = 'seogwipo'; name = '서귀포 시내·중문'; lat = 33.2540; lng = 126.5100 },
  @{ id = 'namwon';   name = '남원·표선';       lat = 33.3000; lng = 126.7600 },
  @{ id = 'daejeong'; name = '대정·안덕';       lat = 33.2400; lng = 126.2900 }
)

if (-not $MockDir -and -not $env:TOURAPI_SERVICE_KEY) {
  Write-Output 'TOURAPI_SERVICE_KEY 가 없어 관광공사 정보를 받지 않았어요. (홈페이지는 예시 데이터로 보여 줘요)'
  exit 0
}

# KorService2(2025년 개편판)를 먼저 쓰고, 안 되면 KorService1 로 다시 시도해요.
$script:svc = 'KorService2'; $script:ver = '2'
function Invoke-Tour([string]$op, [hashtable]$q, [string]$mockName) {
  if ($MockDir) { return Get-Content -Raw -Encoding UTF8 (Join-Path $MockDir $mockName) | ConvertFrom-Json }
  $key = $env:TOURAPI_SERVICE_KEY
  $enc = if ($key -match '%') { $key } else { [Uri]::EscapeDataString($key) }
  foreach ($try in 1, 2) {
    $qs = ($q.GetEnumerator() | ForEach-Object { "$($_.Key)=$([Uri]::EscapeDataString([string]$_.Value))" }) -join '&'
    $url = "https://apis.data.go.kr/B551011/$($script:svc)/$op$($script:ver)?serviceKey=$enc&MobileOS=ETC&MobileApp=RootStay&_type=json&$qs"
    try {
      $j = Invoke-RestMethod -Uri $url -TimeoutSec 40
      if ($j -is [string]) { throw "JSON이 아님: $($j.Substring(0, [Math]::Min(160, $j.Length)))" }
      $code = $j.response.header.resultCode
      if ($code -and $code -ne '0000' -and $code -ne '00') { throw "관광공사 오류 $code : $($j.response.header.resultMsg)" }
      return $j
    } catch {
      if ($try -eq 1 -and $script:svc -eq 'KorService2') { Write-Output "KorService2 실패, KorService1 로 다시 시도: $($_.Exception.Message)"; $script:svc = 'KorService1'; $script:ver = '1'; continue }
      throw
    }
  }
}
function Get-Items($j) {
  $items = $j.response.body.items
  if (-not $items -or $items -is [string]) { return @() }
  return @($items.item)
}
function Get-Img($it) {
  $u = if ($it.firstimage2) { [string]$it.firstimage2 } elseif ($it.firstimage) { [string]$it.firstimage } else { '' }
  return ($u -replace '^http://', 'https://')   # https 페이지에서 사진이 막히지 않게
}

$kst = [DateTime]::UtcNow.AddHours(9)

# ---- 행사·축제 (전국 목록에서 주소가 제주인 것만) ----
$festivals = New-Object System.Collections.ArrayList
$from = $kst.AddDays(-60).ToString('yyyyMMdd')   # 60일 전에 시작해 아직 진행 중인 행사까지
$page = 1
do {
  $j = Invoke-Tour 'searchFestival' @{ numOfRows = 300; pageNo = $page; arrange = 'A'; eventStartDate = $from } 'festival.json'
  $items = Get-Items $j
  foreach ($it in $items) {
    if ([string]$it.addr1 -notmatch '제주') { continue }
    if ([string]$it.eventenddate -lt $kst.ToString('yyyyMMdd')) { continue }
    [void]$festivals.Add([ordered]@{
      id = [string]$it.contentid; title = [string]$it.title
      start = [string]$it.eventstartdate; end = [string]$it.eventenddate
      addr = (([string]$it.addr1 + ' ' + [string]$it.addr2).Trim())
      lat = [double]$it.mapy; lng = [double]$it.mapx; image = Get-Img $it; tel = [string]$it.tel
    })
  }
  $total = [int]$j.response.body.totalCount
  $page++
} while (-not $MockDir -and ($page - 1) * 300 -lt $total -and $page -le 10)

# ---- 음식점 (지역마다 가까운 순) ----
$restaurants = New-Object System.Collections.ArrayList
$seen = @{}
foreach ($r in $REGIONS) {
  try {
    $j = Invoke-Tour 'locationBasedList' @{ numOfRows = 40; pageNo = 1; arrange = 'E'; contentTypeId = 39; mapX = $r.lng; mapY = $r.lat; radius = 6000 } "food-$($r.id).json"
  } catch { Write-Output "$($r.name) 음식점을 받지 못했어요: $($_.Exception.Message)"; continue }
  foreach ($it in (Get-Items $j)) {
    $id = [string]$it.contentid
    if ($seen.ContainsKey($id)) { continue }
    $seen[$id] = 1
    [void]$restaurants.Add([ordered]@{
      id = $id; title = [string]$it.title; region = $r.id
      addr = (([string]$it.addr1 + ' ' + [string]$it.addr2).Trim())
      lat = [double]$it.mapy; lng = [double]$it.mapx; image = Get-Img $it; tel = [string]$it.tel
    })
  }
}

$result = [ordered]@{
  source = 'tourapi'
  service = $script:svc
  generatedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
  festivals = @($festivals)
  restaurants = @($restaurants)
}
[IO.File]::WriteAllText($Out, ($result | ConvertTo-Json -Depth 5 -Compress), (New-Object System.Text.UTF8Encoding $false))
Write-Output "tour.json 저장: 제주 행사 $($festivals.Count)개 · 음식점 $($restaurants.Count)곳 ($($script:svc))"
