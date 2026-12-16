param([string]$XlsxPath, [string]$OutPath)
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::OpenRead($XlsxPath)
function Read-Entry($name) {
  $e = $z.GetEntry($name); if (-not $e) { return $null }
  $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8); $t = $r.ReadToEnd(); $r.Close(); return $t
}
$ns = @{ x = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main' }
$shared = @()
$ssXml = Read-Entry 'xl/sharedStrings.xml'
if ($ssXml) {
  $doc = New-Object Xml.XmlDocument; $doc.LoadXml($ssXml)
  foreach ($si in (Select-Xml -Xml $doc -XPath '//x:si' -Namespace $ns)) {
    $parts = Select-Xml -Xml $si.Node -XPath './/x:t' -Namespace $ns | ForEach-Object { $_.Node.InnerText }
    $shared += ,(($parts) -join '')
  }
}
$sheet = New-Object Xml.XmlDocument; $sheet.LoadXml((Read-Entry 'xl/worksheets/sheet1.xml'))
function ColIndex($ref) {
  $letters = ($ref -replace '\d', ''); $n = 0
  foreach ($ch in $letters.ToCharArray()) { $n = $n * 26 + ([int][char]$ch - 64) }
  return $n - 1
}
$rows = @()
foreach ($rowNode in (Select-Xml -Xml $sheet -XPath '//x:sheetData/x:row' -Namespace $ns)) {
  $cells = @{}; $max = -1
  foreach ($c in (Select-Xml -Xml $rowNode.Node -XPath './x:c' -Namespace $ns)) {
    $cn = $c.Node; $i = ColIndex $cn.GetAttribute('r'); $t = $cn.GetAttribute('t')
    $vNode = Select-Xml -Xml $cn -XPath './x:v' -Namespace $ns
    $val = $null
    if ($t -eq 's' -and $vNode) { $val = $shared[[int]$vNode.Node.InnerText] }
    elseif ($t -eq 'inlineStr') { $val = ((Select-Xml -Xml $cn -XPath './/x:t' -Namespace $ns | ForEach-Object { $_.Node.InnerText }) -join '') }
    elseif ($vNode) { $val = $vNode.Node.InnerText }
    $cells[$i] = $val; if ($i -gt $max) { $max = $i }
  }
  $arr = @(); for ($k = 0; $k -le $max; $k++) { $arr += ,$cells[$k] }
  $rows += ,$arr
}
$z.Dispose()
$json = ConvertTo-Json -InputObject $rows -Depth 4 -Compress
[IO.File]::WriteAllText($OutPath, $json, (New-Object Text.UTF8Encoding($false)))
"rows=$($rows.Count) cols=$($rows[0].Count)"
