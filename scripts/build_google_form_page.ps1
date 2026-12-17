# 구글폼 작업 파일(google-form 폴더)을 웹에서 볼 수 있는 페이지(google-form.html)로 만듭니다.
# 스크립트는 줄 번호와 함께 보여 주고, CSV는 표로 보여 줍니다. 원본 파일 받기 링크도 붙입니다.
# 사용법: 저장소 맨 위 폴더에서  powershell -ExecutionPolicy Bypass -File scripts\build_google_form_page.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding $false
$dir  = Join-Path $root 'google-form'
$formUrl = 'https://docs.google.com/forms/d/e/1FAIpQLScpgP77Ij7p5JHg-SAjnUi21VgV21ibyT3TBq5coc7cn0hwnA/viewform'

function ConvertTo-Html([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

$files = @(
  @{ name = 'build_survey.gs';       kind = 'code'; lang = 'Apps Script';
     title = '1. 설문지 만들기';      desc = '구글폼에 STAY ROOT 기획서 보완 설문 22문항을 만드는 Apps Script입니다. script.new에 붙여 넣고 buildSurvey를 실행합니다.' },
  @{ name = 'fake_responses.gs';     kind = 'code'; lang = 'Apps Script';
     title = '2. 가상 응답 넣기';     desc = '만든 폼에 연습용 가상 응답 50건을 넣는 Apps Script입니다. 난수 시드를 고정해 몇 번을 실행해도 같은 50명이 나옵니다.' },
  @{ name = 'export_fake_csv.js';    kind = 'code'; lang = 'Windows JScript';
     title = '3. CSV로 저장';         desc = '2번과 같은 시드·규칙으로 가상 응답 50건을 CSV 파일로 저장합니다. 윈도우에서 cscript로 실행합니다.' },
  @{ name = 'fake_responses_50.csv'; kind = 'csv';  lang = 'CSV';
     title = '4. 가상 응답 50건';     desc = '3번이 만든 결과입니다. 이 데이터로 설문 리포트를 만들었습니다. 실제 사람의 응답이 아닌 연습용 가상 데이터입니다.' }
)

$tabs = New-Object System.Text.StringBuilder
$panels = New-Object System.Text.StringBuilder
$i = 0
foreach ($f in $files) {
  $path = Join-Path $dir $f.name
  $text = [IO.File]::ReadAllText($path, $utf8).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
  $lines = $text.TrimEnd("`n").Split("`n")
  $id = 'f' + $i
  $sel = if ($i -eq 0) { 'true' } else { 'false' }
  $hidden = if ($i -eq 0) { '' } else { ' hidden' }
  $copyLabel = if ($f.kind -eq 'csv') { 'CSV 복사' } else { '코드 복사' }
  [void]$tabs.Append("<button role=""tab"" id=""tab-$id"" aria-controls=""$id"" aria-selected=""$sel""><span class=""t"">$(ConvertTo-Html $f.title)</span><span class=""n"">$($f.name)</span></button>`n")

  $meta = "<span class=""pill"">$($f.lang)</span><span class=""pill"">$($lines.Count)줄</span><span class=""pill"">$([math]::Round((Get-Item $path).Length / 1KB, 1)) KB</span>"
  [void]$panels.Append("<section role=""tabpanel"" id=""$id"" aria-labelledby=""tab-$id""$hidden>`n")
  [void]$panels.Append("<div class=""phead""><div><h2>$(ConvertTo-Html $f.name)</h2><p>$(ConvertTo-Html $f.desc)</p><div>$meta</div></div>")
  [void]$panels.Append("<div class=""acts""><button class=""btn copy"" data-target=""$id-src"" data-label=""$copyLabel"">$copyLabel</button><a class=""btn"" href=""google-form/$($f.name)"" download>파일 받기</a></div></div>`n")

  if ($f.kind -eq 'code') {
    $body = ($lines | ForEach-Object { '<span class="ln">' + (ConvertTo-Html $_) + "</span>" }) -join "`n"
    [void]$panels.Append("<pre class=""code"" id=""$id-src""><code>$body</code></pre>`n")
  } else {
    $rows = $text | ConvertFrom-Csv
    $cols = $rows[0].PSObject.Properties.Name
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<div class="tablewrap"><table><thead><tr>')
    foreach ($c in $cols) { [void]$sb.Append("<th>$(ConvertTo-Html $c)</th>") }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($r in $rows) {
      [void]$sb.Append('<tr>')
      foreach ($c in $cols) { [void]$sb.Append("<td>$(ConvertTo-Html ([string]$r.$c))</td>") }
      [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table></div>')
    [void]$panels.Append("<p class=""note"">표는 응답 $($rows.Count)건 × 항목 $($cols.Count)개입니다. 옆으로 밀어서 볼 수 있어요.</p>`n")
    [void]$panels.Append($sb.ToString() + "`n")
    [void]$panels.Append("<pre class=""code"" id=""$id-src"" hidden><code>$(ConvertTo-Html $text)</code></pre>`n")
  }
  [void]$panels.Append("</section>`n")
  $i++
}

$html = @"
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>STAY ROOT 구글폼 작업 파일</title>
<style>
  :root { --sand:#f6f1e8; --panel:#fffdf9; --ink:#2f2925; --muted:#7a6e64; --line:#e4d9c8; --clay:#b5633a; --code:#221e1b; }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--sand); color:var(--ink); font-family:"Noto Sans KR","Malgun Gothic","Apple SD Gothic Neo",sans-serif; line-height:1.6; word-break:keep-all; }
  .wrap { max-width:1120px; margin:0 auto; padding:40px 24px 64px; }
  .kicker { font-size:13px; font-weight:700; letter-spacing:.14em; color:var(--clay); margin:0 0 6px; }
  h1 { font-family:"Noto Serif KR","Batang",serif; font-weight:600; font-size:32px; margin:0 0 10px; }
  .lead { color:var(--muted); margin:0 0 18px; }
  .notice { background:#fbeee3; border:1px solid #efcfb6; border-radius:10px; padding:12px 16px; margin:0 0 20px; }
  .links { display:flex; flex-wrap:wrap; gap:8px; margin:0 0 28px; }
  .btn { display:inline-flex; align-items:center; gap:6px; font:inherit; font-size:14px; font-weight:600; padding:8px 14px; border-radius:8px; border:1px solid var(--line); background:var(--panel); color:var(--ink); text-decoration:none; cursor:pointer; }
  .btn:hover { border-color:var(--clay); }
  .btn.main { background:var(--clay); border-color:var(--clay); color:#fff; }
  .btn:focus-visible, [role=tab]:focus-visible { outline:3px solid #e8794a; outline-offset:2px; }
  [role=tablist] { display:grid; grid-template-columns:repeat(4,1fr); gap:8px; margin-bottom:12px; }
  [role=tab] { text-align:left; font:inherit; padding:10px 14px; border-radius:10px; border:1px solid var(--line); background:var(--panel); color:var(--ink); cursor:pointer; }
  [role=tab] .t { display:block; font-weight:700; }
  [role=tab] .n { display:block; font-size:12.5px; color:var(--muted); font-family:Consolas,"D2Coding",monospace; }
  [role=tab][aria-selected=true] { border:2px solid var(--clay); background:#fff; }
  [role=tabpanel] { background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:20px; }
  .phead { display:flex; justify-content:space-between; gap:16px; align-items:flex-start; margin-bottom:14px; }
  .phead h2 { margin:0 0 4px; font-size:20px; font-family:Consolas,"D2Coding",monospace; }
  .phead p { margin:0 0 8px; color:var(--muted); }
  .acts { display:flex; gap:8px; flex:none; }
  .pill { display:inline-block; font-size:12px; padding:2px 10px; border-radius:99px; background:#efe6d8; margin-right:6px; }
  pre.code { margin:0; background:var(--code); color:#efe7dc; border-radius:10px; padding:14px 0; overflow:auto; max-height:70vh; font-size:13.5px; line-height:1.55; counter-reset:ln; }
  pre.code code { font-family:Consolas,"D2Coding",monospace; }
  .ln { white-space:pre; }
  .ln::before { counter-increment:ln; content:counter(ln); display:inline-block; width:3.2em; margin-right:14px; padding-right:10px; text-align:right; color:#8a7e72; border-right:1px solid #3a332d; user-select:none; }
  .note { margin:0 0 8px; color:var(--muted); font-size:14px; }
  .tablewrap { overflow:auto; max-height:70vh; border:1px solid var(--line); border-radius:10px; }
  table { border-collapse:collapse; font-size:13px; background:#fff; }
  th, td { padding:6px 10px; border-bottom:1px solid #eee5d8; border-right:1px solid #f3ece2; text-align:left; vertical-align:top; min-width:90px; max-width:280px; }
  th { position:sticky; top:0; background:#efe6d8; font-family:Consolas,"D2Coding",monospace; font-weight:700; white-space:nowrap; }
  td:first-child, th:first-child { position:sticky; left:0; background:#f7f1e7; min-width:44px; text-align:right; }
  th:first-child { z-index:1; background:#e8dccb; }
  footer { margin-top:28px; color:var(--muted); font-size:13px; }
  @media (max-width:760px) { [role=tablist] { grid-template-columns:1fr 1fr; } .phead { flex-direction:column; } h1 { font-size:26px; } }
</style>
</head>
<body>
<div class="wrap">
  <p class="kicker">STAY ROOT · GOOGLE FORM</p>
  <h1>구글폼 작업 파일</h1>
  <p class="lead">STAY ROOT 기획서 보완 설문을 구글폼으로 만들고, 연습용 가상 응답을 넣고, CSV로 저장한 과정의 파일들입니다. 위 탭을 순서대로 보면 작업 흐름을 따라갈 수 있어요.</p>
  <p class="notice"><b>⚠ 연습용 가상 데이터입니다.</b> 응답은 실제 사람이 아니라 스크립트가 만든 것입니다.</p>
  <div class="links">
    <a class="btn main" href="$formUrl">설문 페이지 열기 (구글폼)</a>
    <a class="btn" href="report.html">설문 리포트 보기</a>
    <a class="btn" href="presentation.html">발표자료 보기</a>
    <a class="btn" href="https://github.com/heungdo/stay-root/tree/main/google-form">GitHub에서 보기</a>
  </div>
  <div role="tablist" aria-label="구글폼 작업 파일">
$($tabs.ToString())  </div>
$($panels.ToString())
  <footer>이 페이지는 scripts/build_google_form_page.ps1이 google-form 폴더의 파일로 자동으로 만듭니다.</footer>
</div>
<script>
(function () {
  const tabs = Array.from(document.querySelectorAll('[role=tab]'));
  function select(t) {
    tabs.forEach(x => { const on = x === t; x.setAttribute('aria-selected', on); x.tabIndex = on ? 0 : -1; document.getElementById(x.getAttribute('aria-controls')).hidden = !on; });
    history.replaceState(null, '', '#' + t.querySelector('.n').textContent);
  }
  tabs.forEach((t, i) => {
    t.tabIndex = i === 0 ? 0 : -1;
    t.addEventListener('click', () => select(t));
    t.addEventListener('keydown', e => {
      const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
      if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; n.focus(); select(n); }
    });
  });
  const want = decodeURIComponent(location.hash.slice(1));
  const hit = tabs.find(t => t.querySelector('.n').textContent === want);
  if (hit) select(hit);
  document.querySelectorAll('.copy').forEach(b => b.addEventListener('click', async () => {
    const text = document.getElementById(b.dataset.target).textContent;
    try { await navigator.clipboard.writeText(text); b.textContent = '복사됨'; }
    catch (e) { b.textContent = '복사 실패'; }
    setTimeout(() => { b.textContent = b.dataset.label; }, 1500);
  }));
})();
</script>
</body>
</html>
"@

[IO.File]::WriteAllText((Join-Path $root 'google-form.html'), $html, $utf8)
Write-Output "google-form.html 생성 완료: 파일 $($files.Count)개"
