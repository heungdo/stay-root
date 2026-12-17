# 기상청 날씨를 받아 weather.json 으로 저장합니다. (홈페이지 stay.html 이 이 파일을 읽어요)
#   - 단기예보(getVilageFcst): 시간대별 기온·하늘·강수형태·강수확률·강수량
#   - 초단기실황(getUltraSrtNcst): 지금 기온·강수형태·1시간 강수량·습도·바람
# 기상청 API 키(공공데이터포털 인증키)는 환경 변수 KMA_SERVICE_KEY 에서만 읽어요. 파일에 쓰지 마세요.
# GitHub Actions(.github/workflows/kma-weather.yml)가 3시간마다 실행하고, 키는 저장소 Secrets 에 둡니다.
#
# 사용법: pwsh -File scripts/fetch_kma_weather.ps1 -Out site/weather.json
#         -MockDir <폴더> : 그 폴더의 vilage.json / ncst.json 을 기상청 답 대신 읽어요 (시험용)
param([string]$Out = 'weather.json', [double]$Lat = 33.394, [double]$Lon = 126.240, [string]$MockDir)

$ErrorActionPreference = 'Stop'

# 위도·경도 → 기상청 격자 (nx, ny). 기상청 공개 변환식(LCC)을 그대로 옮긴 것.
function Convert-ToKmaGrid([double]$lat, [double]$lon) {
  $RE = 6371.00877; $GRID = 5.0; $SLAT1 = 30.0; $SLAT2 = 60.0; $OLON = 126.0; $OLAT = 38.0; $XO = 43; $YO = 136
  $DEG = [Math]::PI / 180.0
  $re = $RE / $GRID; $slat1 = $SLAT1 * $DEG; $slat2 = $SLAT2 * $DEG; $olon = $OLON * $DEG; $olat = $OLAT * $DEG
  $sn = [Math]::Tan([Math]::PI * 0.25 + $slat2 * 0.5) / [Math]::Tan([Math]::PI * 0.25 + $slat1 * 0.5)
  $sn = [Math]::Log([Math]::Cos($slat1) / [Math]::Cos($slat2)) / [Math]::Log($sn)
  $sf = [Math]::Tan([Math]::PI * 0.25 + $slat1 * 0.5); $sf = [Math]::Pow($sf, $sn) * [Math]::Cos($slat1) / $sn
  $ro = [Math]::Tan([Math]::PI * 0.25 + $olat * 0.5); $ro = $re * $sf / [Math]::Pow($ro, $sn)
  $ra = [Math]::Tan([Math]::PI * 0.25 + $lat * $DEG * 0.5); $ra = $re * $sf / [Math]::Pow($ra, $sn)
  $theta = $lon * $DEG - $olon
  if ($theta -gt [Math]::PI) { $theta -= 2.0 * [Math]::PI }
  if ($theta -lt -[Math]::PI) { $theta += 2.0 * [Math]::PI }
  $theta *= $sn
  return @{ nx = [int][Math]::Floor($ra * [Math]::Sin($theta) + $XO + 0.5); ny = [int][Math]::Floor($ro - $ra * [Math]::Cos($theta) + $YO + 0.5) }
}

$grid = Convert-ToKmaGrid $Lat $Lon
$kst = [DateTime]::UtcNow.AddHours(9)

# 단기예보 발표 시각: 02·05·08·11·14·17·20·23시 (발표 10분 뒤부터 받을 수 있어요)
$vb = $null
foreach ($h in 23, 20, 17, 14, 11, 8, 5, 2) {
  $t = $kst.Date.AddHours($h).AddMinutes(10)
  if ($kst -ge $t) { $vb = $kst.Date.AddHours($h); break }
}
if (-not $vb) { $vb = $kst.Date.AddDays(-1).AddHours(23) }
# 초단기실황: 매시 정각 자료, 40분 뒤부터
$nb = $kst.Date.AddHours($kst.Hour)
if ($kst.Minute -lt 40) { $nb = $nb.AddHours(-1) }

function Get-KmaItems([string]$op, [DateTime]$base, [string]$mockName) {
  if ($MockDir) { $j = Get-Content -Raw -Encoding UTF8 (Join-Path $MockDir $mockName) | ConvertFrom-Json }
  else {
    $key = $env:KMA_SERVICE_KEY
    $enc = if ($key -match '%') { $key } else { [Uri]::EscapeDataString($key) }   # 'Encoding' 키도 'Decoding' 키도 받아요
    $url = "https://apis.data.go.kr/1360000/VilageFcstInfoService_2.0/$op" +
      "?serviceKey=$enc&pageNo=1&numOfRows=1000&dataType=JSON" +
      "&base_date=$($base.ToString('yyyyMMdd'))&base_time=$($base.ToString('HHmm'))&nx=$($grid.nx)&ny=$($grid.ny)"
    $j = Invoke-RestMethod -Uri $url -TimeoutSec 30
    if ($j -is [string]) { throw "기상청 답이 JSON이 아니에요 (키가 틀렸거나 서비스 신청 전일 수 있어요): $($j.Substring(0, [Math]::Min(200, $j.Length)))" }
  }
  $code = $j.response.header.resultCode
  if ($code -ne '00') { throw "기상청 오류 $code : $($j.response.header.resultMsg)" }
  return @($j.response.body.items.item)
}

if (-not $MockDir -and -not $env:KMA_SERVICE_KEY) {
  Write-Output 'KMA_SERVICE_KEY 가 없어 기상청 날씨를 받지 않았어요. (홈페이지는 임시 공개 예보로 보여 줘요)'
  exit 0
}

# 단기예보 → 시간대별
$fc = Get-KmaItems 'getVilageFcst' $vb 'vilage.json'
$slots = [ordered]@{}
foreach ($it in $fc) {
  $k = "$($it.fcstDate)$($it.fcstTime)"
  if (-not $slots.Contains($k)) { $slots[$k] = @{} }
  $slots[$k][$it.category] = $it.fcstValue
}
function ConvertTo-Num($v) { $d = 0.0; if ([double]::TryParse([string]$v, [ref]$d)) { return $d } return $null }
$hourly = foreach ($k in $slots.Keys) {
  $s = $slots[$k]
  if (-not $s.ContainsKey('TMP')) { continue }
  [ordered]@{
    time = '{0}-{1}-{2}T{3}:{4}' -f $k.Substring(0, 4), $k.Substring(4, 2), $k.Substring(6, 2), $k.Substring(8, 2), $k.Substring(10, 2)
    tmp = ConvertTo-Num $s['TMP']; sky = ConvertTo-Num $s['SKY']; pty = ConvertTo-Num $s['PTY']; pop = ConvertTo-Num $s['POP']
    pcp = [string]$s['PCP']
  }
}

# 초단기실황 → 지금
$current = $null
try {
  $nc = Get-KmaItems 'getUltraSrtNcst' $nb 'ncst.json'
  $v = @{}; foreach ($it in $nc) { $v[$it.category] = $it.obsrValue }
  $current = [ordered]@{
    time = $nb.ToString('yyyy-MM-ddTHH:mm'); t1h = ConvertTo-Num $v['T1H']; rn1 = ConvertTo-Num $v['RN1']
    pty = ConvertTo-Num $v['PTY']; reh = ConvertTo-Num $v['REH']; wsd = ConvertTo-Num $v['WSD']
  }
} catch { Write-Output "초단기실황을 받지 못했어요 (예보만 저장): $($_.Exception.Message)" }

$result = [ordered]@{
  source = 'kma'
  generatedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
  issued = $vb.ToString('yyyy-MM-ddTHH:mm')
  location = [ordered]@{ name = '제주시 한림읍 협재리 (예시 위치)'; lat = $Lat; lon = $Lon; nx = $grid.nx; ny = $grid.ny }
  current = $current
  hourly = @($hourly)
}
$json = $result | ConvertTo-Json -Depth 6
[IO.File]::WriteAllText($Out, $json, (New-Object System.Text.UTF8Encoding $false))
Write-Output "weather.json 저장: 격자 $($grid.nx),$($grid.ny) · 예보 $(@($hourly).Count)시간 · 발표 $($vb.ToString('MM-dd HH:mm'))"
