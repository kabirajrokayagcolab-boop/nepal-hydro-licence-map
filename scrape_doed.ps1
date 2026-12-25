# Scrapes DoED hydropower licence tables into data/licenses.json
# Usage: powershell -ExecutionPolicy Bypass -File scrape_doed.ps1 [-Offline]   (-Offline re-reads the pages saved in data/cache, for testing)
param([switch]$Offline)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$pages = [ordered]@{
  'hydrolessthan1'       = @{ cat = 'Survey Licence';             size = '<1 MW' }
  'hydromorethan1'       = @{ cat = 'Survey Licence';             size = '>1 MW' }
  'clhydrolessthan1'     = @{ cat = 'Generation Licence';         size = '<1 MW' }
  'clhydromorethan1'     = @{ cat = 'Generation Licence';         size = '>1 MW' }
  'appslhydrolessthan1'  = @{ cat = 'Survey Application';         size = '<1 MW' }
  'appslhydromorethan1'  = @{ cat = 'Survey Application';         size = '>1 MW' }
  'appclhydro'           = @{ cat = 'Generation Application';     size = 'All'   }
  'powerplantslessthan1' = @{ cat = 'Operating';                  size = '<1 MW' }
  'powerplantsmorethan1' = @{ cat = 'Operating';                  size = '>1 MW' }
  'slc'                  = @{ cat = 'Cancelled Survey Licence';         size = 'All' }
  'glc'                  = @{ cat = 'Cancelled Generation Licence';     size = 'All' }
  'generationcanceled'   = @{ cat = 'Cancelled Generation Application'; size = 'All' }
  'canceled_hydro'       = @{ cat = 'Cancelled Survey Application';     size = 'All' }
}

function Clean([string]$s) {
  $s = [regex]::Replace($s, '<[^>]+>', ' ')
  $s = [System.Net.WebUtility]::HtmlDecode($s)
  return ([regex]::Replace($s, '\s+', ' ')).Trim()
}

# DMS like 29o 15' 13"  -> decimal degrees
function Dms([string]$s) {
  $m = [regex]::Match($s, '(\d+(?:\.\d+)?)\D+(\d+(?:\.\d+)?)?\D*(\d+(?:\.\d+)?)?')
  if (-not $m.Success) { return $null }
  $d = [double]$m.Groups[1].Value
  $mi = if ($m.Groups[2].Success) { [double]$m.Groups[2].Value } else { 0 }
  $se = if ($m.Groups[3].Success) { [double]$m.Groups[3].Value } else { 0 }
  return [math]::Round($d + $mi / 60 + $se / 3600, 7)
}

$wc = New-Object System.Net.WebClient
$wc.Encoding = [System.Text.Encoding]::UTF8
$wc.Headers.Add('User-Agent', 'Mozilla/5.0 (licence-map research)')

$outDir = Join-Path $PSScriptRoot 'data'
$cacheDir = Join-Path $outDir 'cache'
New-Item -ItemType Directory -Force $cacheDir | Out-Null
$prevFile = Join-Path $outDir 'licenses.json'
$prevData = if (Test-Path $prevFile) { [IO.File]::ReadAllText($prevFile, [Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
$prev = if ($prevData) { @($prevData.records | Where-Object { $_.id -notlike 'ibn-*' }) } else { @() }
$all = New-Object System.Collections.ArrayList
$issues = New-Object System.Collections.ArrayList
$status = [ordered]@{}
# ---------- download: a first pass over all pages, then up to 2 later passes for pages that failed ----------
# DoED's server often returns 500/503 for a few pages at a time; waiting a few minutes usually clears it.
$htmlOf = @{}
function Get-Page([string]$p, [int]$tries) {
  for ($try = 1; $try -le $tries; $try++) {
    try {
      if ($Offline) { return [IO.File]::ReadAllText((Join-Path $cacheDir "$p.html"), [Text.Encoding]::UTF8) }
      return $wc.DownloadString("https://doed.gov.np/pages/$p/")
    } catch { Write-Host "  $p attempt $try failed: $($_.Exception.Message)"; if ($try -lt $tries -and -not $Offline) { Start-Sleep -Seconds (8 * $try) } }
  }
  return $null
}
foreach ($p in $pages.Keys) {
  $h = Get-Page $p 3; if ($h) { $htmlOf[$p] = $h }
  if (-not $Offline) { Start-Sleep -Seconds 5 }   # be polite to the DoED server
}
foreach ($wait in 180, 420) {
  $missing = @($pages.Keys | Where-Object { -not $htmlOf[$_] })
  if ($missing.Count -eq 0) { break }
  Write-Host "  $($missing.Count) page(s) failed ($($missing -join ', ')); waiting $([int]($wait / 60)) min and trying them again"
  if (-not $Offline) { Start-Sleep -Seconds $wait }
  foreach ($p in $missing) {
    $h = Get-Page $p 2; if ($h) { $htmlOf[$p] = $h; Write-Host "  $p : loaded on a later pass" }
    if (-not $Offline) { Start-Sleep -Seconds 5 }
  }
}

foreach ($p in $pages.Keys) {
  $status[$p] = 'live'
  $cacheFile = Join-Path $cacheDir "$p.html"
  $kept = @($prev | Where-Object { $_.id -like "$p-*" })
  $html = $htmlOf[$p]
  if (-not $html) {
    # never fall back to an old HTML copy here: that could make licences look added or removed. Keep last run's records instead.
    Write-Host "  $p : DOWNLOAD FAILED, keeping $($kept.Count) records from the previous run"
    foreach ($k in $kept) { [void]$all.Add($k) }
    $status[$p] = 'failed (previous data kept)'
    continue
  }
  $start = $all.Count
  $table = [regex]::Match($html, '(?s)<table.*?</table>').Value
  $rows = [regex]::Matches($table, '(?s)<tr.*?</tr>')
  # header, expanding colspans
  $cols = @()
  foreach ($c in [regex]::Matches($rows[0].Value, '(?s)<t[hd]([^>]*)>(.*?)</t[hd]>')) {
    $name = ((Clean $c.Groups[2].Value) -replace '[^\x20-\x7E]', '').Trim()
    $span = 1; $sm = [regex]::Match($c.Groups[1].Value, 'colspan="?(\d+)'); if ($sm.Success) { $span = [int]$sm.Groups[1].Value }
    if ($name -match '^Lati') { $cols += 'lat1', 'lat2' }
    elseif ($name -match '^Longi') { $cols += 'lon1', 'lon2' }
    else { for ($i = 0; $i -lt $span; $i++) { $cols += $name } }
  }
  $n = 0
  for ($r = 1; $r -lt $rows.Count; $r++) {
    $cells = @([regex]::Matches($rows[$r].Value, '(?s)<td[^>]*>(.*?)</td>') | ForEach-Object { Clean $_.Groups[1].Value })
    if ($cells.Count -lt 8) { continue }
    $rec = @{}
    for ($i = 0; $i -lt [math]::Min($cells.Count, $cols.Count); $i++) { $rec[$cols[$i]] = $cells[$i] }
    $lat = @((Dms $rec.lat1), (Dms $rec.lat2)) | Sort-Object
    $lon = @((Dms $rec.lon1), (Dms $rec.lon2)) | Sort-Object
    $o = [ordered]@{
      id       = "$p-$r"
      cat      = $pages[$p].cat
      size     = $pages[$p].size
      name     = $rec['Project']
      mw       = $rec['Capacity (MW)']
      river    = $rec['River']
      licNo    = if ($rec['Lic No']) { $rec['Lic No'] } else { $rec['Appn No'] }
      date     = if ($rec['Isuue Date']) { $rec['Isuue Date'] } elseif ($rec['Appn Date']) { $rec['Appn Date'] } else { $rec['Decision Date'] }
      validity = $rec['Validity']
      promoter = $rec['Promoter']
      address  = $rec['Address']
      district = $rec['VDC/District']
      remarks  = if ($rec['Remarks']) { $rec['Remarks'] } else { $rec['C O D'] }
      cod      = $rec['C O D']
      raw      = @($rec.lat1, $rec.lat2, $rec.lon1, $rec.lon2)
      bbox     = @($lon[0], $lat[0], $lon[1], $lat[1])   # minLon,minLat,maxLon,maxLat (Nepal 1981 datum)
    }
    $ok = ($null -ne $lat[0]) -and ($null -ne $lon[0]) -and $lat[0] -gt 26 -and $lat[1] -lt 31 -and $lon[0] -gt 80 -and $lon[1] -lt 89 -and ($lat[1] - $lat[0]) -lt 1 -and ($lon[1] - $lon[0]) -lt 1
    if (-not $ok) { [void]$issues.Add("$p row $r '$($o.name)': $($o.raw -join ' / ')"); $o.bbox = $null }
    [void]$all.Add($o); $n++
  }
  # guard: an empty or half-size table usually means a DoED error/maintenance page, not mass cancellations
  if ($n -eq 0 -or ($kept.Count -ge 20 -and $n -lt 0.5 * $kept.Count)) {
    Write-Host "  $p : only $n rows (previously $($kept.Count)), looks broken; keeping previous records"
    if ($all.Count -gt $start) { $all.RemoveRange($start, $all.Count - $start) }
    foreach ($k in $kept) { [void]$all.Add($k) }
    $status[$p] = "suspicious ($n rows, previous data kept)"
    continue
  }
  [IO.File]::WriteAllText($cacheFile, $html, (New-Object System.Text.UTF8Encoding $false))
  Write-Host ("{0,-22} {1,4} records" -f $p, $n)
}

# ---------- change detection against the previous run ----------
$now = Get-Date; $today = $now.ToString('yyyy-MM-dd')
$prevScraped = if ($prevData -and $prevData.scraped) { $prevData.scraped } else { $today }
function Key($r) { (("$($r.cat)|$($r.licNo)|$($r.name)") -replace '\s+', ' ').Trim().ToLower() }
function SetF($r, $k, $v) { if ($r -is [System.Collections.IDictionary]) { $r[$k] = $v } else { $r | Add-Member -NotePropertyName $k -NotePropertyValue $v -Force } }
function Brief($r) { [ordered]@{ id = $r.id; name = $r.name; cat = $r.cat; size = $r.size; mw = $r.mw; licNo = $r.licNo; date = $r.date; district = $r.district; promoter = $r.promoter } }
# the same project can be listed more than once (e.g. repeated cancelled applications): pair copies in table order
$cnt = @{}; $prevMap = @{}
foreach ($r in $prev) { $b = Key $r; $cnt[$b] = 1 + [int]$cnt[$b]; $k = "$b#$($cnt[$b])"; $prevMap[$k] = $r }
$cnt = @{}; $seen = @{}
$added = New-Object System.Collections.ArrayList; $changed = New-Object System.Collections.ArrayList
foreach ($r in $all) {
  $b = Key $r; $cnt[$b] = 1 + [int]$cnt[$b]; $k = "$b#$($cnt[$b])"; $seen[$k] = $true; $o = $prevMap[$k]
  if ($o) {
    SetF $r 'firstSeen' $(if ($o.firstSeen) { $o.firstSeen } else { $prevScraped })
    $diff = @()
    if ((@($o.raw) -join '|') -ne (@($r.raw) -join '|')) { $diff += 'coordinates' }
    foreach ($f in 'mw', 'validity', 'promoter', 'river', 'date') { if ("$($o.$f)" -ne "$($r.$f)") { $diff += $f } }
    if ($diff.Count) { $b = Brief $r; $b.fields = $diff; [void]$changed.Add($b) }
  } else {
    SetF $r 'firstSeen' $(if ($prevData) { $today } else { $prevScraped })
    if ($prevData) { [void]$added.Add((Brief $r)) }
  }
}
$removed = @($prevMap.Keys | Where-Object { -not $seen[$_] } | ForEach-Object { Brief $prevMap[$_] })
$chFile = Join-Path $outDir 'changes.json'
$log = if (Test-Path $chFile) { @(([IO.File]::ReadAllText($chFile, [Text.Encoding]::UTF8) | ConvertFrom-Json).checks) } else { @() }
$entry = [ordered]@{ checked = $now.ToString('yyyy-MM-dd HH:mm'); total = $all.Count; pages = $status; added = $added; removed = $removed; changed = $changed }
$log = @($entry) + @($log | Select-Object -First 179)   # keep about six months of daily checks
$chJson = [ordered]@{ checks = $log } | ConvertTo-Json -Depth 6 -Compress
[IO.File]::WriteAllText($chFile, $chJson, (New-Object System.Text.UTF8Encoding $false))
[IO.File]::WriteAllText((Join-Path $outDir 'changes.js'), "window.CHANGES=$chJson;", (New-Object System.Text.UTF8Encoding $false))
$failed = @($status.Values | Where-Object { $_ -ne 'live' }).Count
$line = "{0}  total {1}  new {2}  removed {3}  changed {4}  pages not updated {5}" -f $entry.checked, $all.Count, $added.Count, $removed.Count, $changed.Count, $failed
Add-Content -Path (Join-Path $outDir 'update_log.txt') -Value $line -Encoding UTF8
Write-Host $line
$added | ForEach-Object { Write-Host "  + $($_.cat): $($_.name) ($($_.mw) MW)" }
$removed | ForEach-Object { Write-Host "  - $($_.cat): $($_.name) ($($_.mw) MW)" }

$meta = [ordered]@{ source = 'https://doed.gov.np'; scraped = $today; checked = $entry.checked; pages = $status; datum = 'Nepal 1981 (EPSG:6207)'; count = $all.Count; records = $all }
$json = $meta | ConvertTo-Json -Depth 5 -Compress
[IO.File]::WriteAllText((Join-Path $outDir 'licenses.json'), $json, (New-Object System.Text.UTF8Encoding $false))
# JS wrapper so index.html works when opened straight from disk (file://)
[IO.File]::WriteAllText((Join-Path $outDir 'licenses.js'), "window.DOED=$json;", (New-Object System.Text.UTF8Encoding $false))
Write-Host "Total: $($all.Count)  | bad coordinates: $($issues.Count)"
& (Join-Path $PSScriptRoot 'merge_ibn.ps1')
$issues | ForEach-Object { Write-Host "  ! $_" }
