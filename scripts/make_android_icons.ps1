# STAY ROOT 로고(images/stay-root-logo.jpg)의 가운데 나무 그림만 잘라 안드로이드 앱 아이콘을 만들어요.
# 다시 만들 때: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\make_android_icons.ps1
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$src = [System.Drawing.Image]::FromFile((Join-Path $root 'images\stay-root-logo.jpg'))
$res = Join-Path $root 'android\app\src\main\res'
$bg = [System.Drawing.ColorTranslator]::FromHtml('#3A342E')   # 로고 바탕의 평균 색 (colors.xml의 basalt와 같아요)

# 나무 그림(로고 1024px 기준) 가운데와, 'ROOT' 글자가 들어오지 않는 크기
$cx = 512; $cy = 408; $side = 350
$from = New-Object System.Drawing.Rectangle ($cx - $side / 2), ($cy - $side / 2), $side, $side

function New-Icon([int]$size, [double]$art, [bool]$round, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
  $g.Clear([System.Drawing.Color]::Transparent)
  if ($round) {
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath; $r = [int]($size * 0.22); $e = $size - 1
    $gp.AddArc(0, 0, 2*$r, 2*$r, 180, 90); $gp.AddArc($e-2*$r, 0, 2*$r, 2*$r, 270, 90)
    $gp.AddArc($e-2*$r, $e-2*$r, 2*$r, 2*$r, 0, 90); $gp.AddArc(0, $e-2*$r, 2*$r, 2*$r, 90, 90); $gp.CloseFigure()
    $g.SetClip($gp)
  }
  $g.Clear($bg)
  $w = [int]($size * $art); $o = [int](($size - $w) / 2)
  $g.DrawImage($src, (New-Object System.Drawing.Rectangle $o, $o, $w, $w), $from, [System.Drawing.GraphicsUnit]::Pixel)
  $g.Dispose()
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

$dens = @{ mdpi = 1; hdpi = 1.5; xhdpi = 2; xxhdpi = 3; xxxhdpi = 4 }
foreach ($d in $dens.Keys) {
  $f = $dens[$d]
  # 예전 휴대폰용(48dp): 모서리 둥근 네모 안에 나무가 거의 꽉 차게
  New-Icon ([int](48 * $f)) 0.96 $true (Join-Path $res "mipmap-$d\ic_launcher.png")
  # 요즘 휴대폰용 적응형 아이콘 앞그림(108dp): 휴대폰이 보여 주는 가운데 72dp보다 조금 넓게(78dp) 그려
  # 잘린 가장자리는 안 보이고, 나무(약 62dp)는 늘 보이는 66dp 안에 들어가요
  New-Icon ([int](108 * $f)) 0.72 $false (Join-Path $res "mipmap-$d\ic_launcher_foreground.png")
}
New-Icon 512 0.96 $true (Join-Path $root 'android\icon-512.png')
$src.Dispose()
'icons ok'
