# STAY ROOT 앱 내려받기 QR코드 만들기 → docs/stay-root-app-qr.png
# 주소는 '가장 최근 Release의 stay-root.apk' 라서, 새 버전을 올려도 QR코드는 그대로 써요.
# 다시 만들 때: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\make_app_qr.ps1
param([string]$Url = 'https://github.com/heungdo/stay-root/releases/latest/download/stay-root.apk')
$root = Split-Path -Parent $PSScriptRoot
Add-Type -Path (Join-Path $PSScriptRoot 'QrMini.cs')
Add-Type -AssemblyName System.Drawing
$q = [QrMini]::Encode($Url); $n = $q.GetLength(0)
$cell = 14; $quiet = 4; $qrPx = ($n + 2 * $quiet) * $cell
$W = $qrPx + 80; $H = $qrPx + 220
$bmp = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.TextRenderingHint = 'AntiAliasGridFit'
$g.Clear([System.Drawing.ColorTranslator]::FromHtml('#F7F4EF'))
$g.FillRectangle([System.Drawing.Brushes]::White, 40, 40, $qrPx, $qrPx)
$ink = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#1E1B18'))
for ($r = 0; $r -lt $n; $r++) { for ($c = 0; $c -lt $n; $c++) { if ($q[$r, $c]) { $g.FillRectangle($ink, 40 + ($c + $quiet) * $cell, 40 + ($r + $quiet) * $cell, $cell, $cell) } } }
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = 'Center'
$brown = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#3A342E'))
$muted = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#6B625A'))
$g.DrawString('STAY ROOT 앱 받기', (New-Object System.Drawing.Font 'Malgun Gothic', 28, ([System.Drawing.FontStyle]::Bold)), $brown, (New-Object System.Drawing.RectangleF 0, ($qrPx + 62), $W, 60), $fmt)
$g.DrawString('안드로이드 휴대폰 카메라로 찍어 주세요', (New-Object System.Drawing.Font 'Malgun Gothic', 16), $muted, (New-Object System.Drawing.RectangleF 0, ($qrPx + 120), $W, 40), $fmt)
$g.DrawString('가상 숙소 · 부트캠프 과제용 · github.com/heungdo/stay-root', (New-Object System.Drawing.Font 'Malgun Gothic', 12), $muted, (New-Object System.Drawing.RectangleF 0, ($qrPx + 160), $W, 36), $fmt)
$g.Dispose()
$out = Join-Path $root 'docs\stay-root-app-qr.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
"QR 버전 $([QrMini]::LastVersion), 마스크 $([QrMini]::LastMask), ${n}x${n} 칸 → $out"
