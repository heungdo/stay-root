# Windows 기본 한국어 목소리(Microsoft Heami)로 narration.txt 를 문장마다 WAV 파일로 만들어요.
# 인터넷 연결이나 설치가 필요 없어요. 대본 문장은 이 컴퓨터 밖으로 나가지 않아요.
#
# 실행:  powershell -NoProfile -ExecutionPolicy Bypass -File presentation\video\make-voice.ps1
# 옵션:  -Rate 1   (말 빠르기, -10 느림 ~ 10 빠름, 기본 1)
#        -Volume 100
param(
  [int]$Rate = 1,
  [int]$Volume = 100,
  [string]$Voice = 'Microsoft Heami Desktop'
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$src  = Join-Path $here 'narration.txt'
$out  = Join-Path $here 'voice'
New-Item -ItemType Directory -Force $out | Out-Null

$tts = New-Object System.Speech.Synthesis.SpeechSynthesizer
$names = $tts.GetInstalledVoices() | ForEach-Object { $_.VoiceInfo.Name }
if ($names -contains $Voice) {
  $tts.SelectVoice($Voice)
} else {
  # 고른 목소리가 없으면: 한국어 목소리 → 그것도 없으면 Windows 기본 목소리
  $ko = $tts.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq 'ko-KR' } | Select-Object -First 1
  if ($ko) { $tts.SelectVoice($ko.VoiceInfo.Name) }
  Write-Host "목소리 '$Voice' 가 없어서 '$($tts.Voice.Name)' 로 만들어요."
  $Voice = $tts.Voice.Name
}
$tts.Rate = $Rate
$tts.Volume = $Volume
# 영상용: 48kHz 16bit 모노
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(48000, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)

$rows = @()
foreach ($line in [System.IO.File]::ReadAllLines($src, [System.Text.Encoding]::UTF8)) {
  if ($line -match '^\s*(#|$)') { continue }
  $id, $slide, $text = $line -split '\|', 3
  $wav = Join-Path $out "$id.wav"
  $tts.SetOutputToWaveFile($wav, $fmt)
  $tts.Speak($text)
  $tts.SetOutputToNull()
  $sec = [math]::Round(((Get-Item $wav).Length - 44) / (48000 * 2), 2)
  $rows += [pscustomobject]@{ 파일 = "$id.wav"; 슬라이드 = [int]$slide; 초 = $sec; 문장 = $text }
}
$tts.Dispose()

# 길이 목록: 나중에 영상을 합칠 때 장마다 머무는 시간으로 써요.
$rows | Export-Csv (Join-Path $out 'durations.csv') -NoTypeInformation -Encoding UTF8
$rows | Format-Table 파일, 슬라이드, 초 -AutoSize | Out-String | Write-Host
$total = ($rows | Measure-Object 초 -Sum).Sum
Write-Host ("목소리: {0} · 빠르기 {1} · 합계 {2}초 (시연 녹화 시간 제외)" -f $Voice, $Rate, [math]::Round($total, 1))
