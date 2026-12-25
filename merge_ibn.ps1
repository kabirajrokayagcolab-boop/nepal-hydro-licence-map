# Merges data/ibn.json (IBN-facilitated projects) into data/licenses.json and rewrites data/licenses.js.
# Safe to run repeatedly. scrape_doed.ps1 calls it at the end.
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'data'
$utf8 = New-Object System.Text.UTF8Encoding $false
$data = [IO.File]::ReadAllText((Join-Path $dir 'licenses.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$ibn  = [IO.File]::ReadAllText((Join-Path $dir 'ibn.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json

function Dms([string]$s) {
  $m = [regex]::Match($s, '(\d+(?:\.\d+)?)\D+(\d+(?:\.\d+)?)?\D*(\d+(?:\.\d+)?)?')
  if (-not $m.Success) { return $null }
  return [math]::Round([double]$m.Groups[1].Value + [double]("0" + $m.Groups[2].Value) / 60 + [double]("0" + $m.Groups[3].Value) / 3600, 7)
}

# reset earlier merges
$recs = @($data.records | Where-Object { $_.id -notlike 'ibn-*' })
foreach ($r in $recs) { foreach ($k in 'ibn', 'ibnName', 'ibnStatus', 'ibnRemark', 'ibnNote') { $r.PSObject.Properties.Remove($k) } }

$i = 0; $matched = 0; $added = 0; $missing = @()
foreach ($p in $ibn.projects) {
  $i++
  $tag = @{ ibn = $true; ibnName = "$($p.name) ($($p.mw) MW, IBN no. $($p.sn))"; ibnStatus = $p.status; ibnRemark = $p.remark; ibnNote = $p.note }
  if ($p.match) {
    $hit = @($recs | Where-Object { $_.cat -eq $p.match.cat -and $_.name -eq $p.match.name })
    if ($hit.Count -eq 0) { $missing += "$($p.name) -> $($p.match.cat) / $($p.match.name)"; continue }
    foreach ($k in $tag.Keys) { $hit[0] | Add-Member -NotePropertyName $k -NotePropertyValue $tag[$k] -Force }
    $matched++
  } elseif ($p.raw) {
    $lat = @((Dms $p.raw[0]), (Dms $p.raw[1])) | Sort-Object
    $lon = @((Dms $p.raw[2]), (Dms $p.raw[3])) | Sort-Object
    $o = [ordered]@{ id = "ibn-$i"; cat = 'IBN Project (from IBN letter)'; size = 'All'; name = $p.name; mw = $p.mw; river = ''
      licNo = ''; date = ''; validity = ''; promoter = ''; address = ''; district = ''; remarks = ''; cod = $null
      raw = $p.raw; bbox = @($lon[0], $lat[0], $lon[1], $lat[1]) }
    foreach ($k in $tag.Keys) { $o[$k] = $tag[$k] }
    $recs += [pscustomobject]$o; $added++
  } else { $missing += "$($p.name): no coordinates in IBN letter" }
}
$data.records = $recs
$data.count = $recs.Count
$data | Add-Member -NotePropertyName ibnSource -NotePropertyValue $ibn.source -Force
$json = $data | ConvertTo-Json -Depth 6 -Compress
[IO.File]::WriteAllText((Join-Path $dir 'licenses.json'), $json, $utf8)
[IO.File]::WriteAllText((Join-Path $dir 'licenses.js'), "window.DOED=$json;", $utf8)
Write-Host "IBN: $matched tagged on DoED records, $added plotted from the IBN letter, total records $($recs.Count)"
$missing | ForEach-Object { Write-Host "  - $_" }
