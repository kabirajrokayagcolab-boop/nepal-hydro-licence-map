# Downloads Nepal rivers, power lines and substations from OpenStreetMap (Overpass API)
# and protected areas, and writes compact JS data files for the map: data/grid.js, data/rivers.js, data/protected.js
# Data (c) OpenStreetMap contributors, ODbL.
# Usage: powershell -ExecutionPolicy Bypass -File fetch_osm.ps1 [-Only grid|rivers|protected]
param([string]$Only = '')
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$dir = Join-Path $PSScriptRoot 'data'
$raw = Join-Path $dir 'cache'
New-Item -ItemType Directory -Force $raw | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding $false
$endpoints = 'https://overpass-api.de/api/interpreter', 'https://overpass.kumi.systems/api/interpreter'

function Get-Overpass([string]$name, [string]$query) {
  $file = Join-Path $raw "$name.json"
  foreach ($ep in $endpoints) {
    for ($t = 1; $t -le 2; $t++) {
      try {
        Write-Host "  $name <- $ep (try $t)"
        $wc = New-Object System.Net.WebClient
        $wc.Encoding = [Text.Encoding]::UTF8
        $wc.Headers.Add('User-Agent', 'hydro-licence-map/0.1')
        $wc.Headers.Add('Content-Type', 'application/x-www-form-urlencoded')
        $txt = $wc.UploadString($ep, 'data=' + [Uri]::EscapeDataString($query))
        [IO.File]::WriteAllText($file, $txt, $utf8)
        return ($txt | ConvertFrom-Json)
      } catch { Write-Host "    failed: $($_.Exception.Message)"; Start-Sleep -Seconds (15 * $t) }
    }
  }
  if (Test-Path $file) { Write-Host "  $name : using cached copy"; return ([IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) | ConvertFrom-Json) }
  throw "Could not download $name"
}

# Douglas-Peucker simplification on [lon,lat] arrays (tolerance in degrees)
function Simplify($pts, [double]$tol) {
  if ($pts.Count -le 2) { return ,$pts }
  $keep = New-Object bool[] $pts.Count; $keep[0] = $true; $keep[$pts.Count - 1] = $true
  $stack = New-Object System.Collections.Stack; $stack.Push(@(0, ($pts.Count - 1)))
  while ($stack.Count) {
    $s = $stack.Pop(); $a = $s[0]; $b = $s[1]
    $ax = $pts[$a][0]; $ay = $pts[$a][1]; $dx = $pts[$b][0] - $ax; $dy = $pts[$b][1] - $ay; $len = [math]::Sqrt($dx * $dx + $dy * $dy)
    $max = 0; $idx = -1
    for ($i = $a + 1; $i -lt $b; $i++) {
      $d = if ($len -eq 0) { [math]::Sqrt([math]::Pow($pts[$i][0] - $ax, 2) + [math]::Pow($pts[$i][1] - $ay, 2)) } else { [math]::Abs($dy * $pts[$i][0] - $dx * $pts[$i][1] + ($pts[$b][0] * $ay) - ($pts[$b][1] * $ax)) / $len }
      if ($d -gt $max) { $max = $d; $idx = $i }
    }
    if ($max -gt $tol -and $idx -gt 0) { $keep[$idx] = $true; $stack.Push(@($a, $idx)); $stack.Push(@($idx, $b)) }
  }
  $out = New-Object System.Collections.ArrayList
  for ($i = 0; $i -lt $pts.Count; $i++) { if ($keep[$i]) { [void]$out.Add($pts[$i]) } }
  return ,$out
}
function Line($geom, [double]$tol) {
  $pts = @($geom | ForEach-Object { ,@([math]::Round($_.lon, 5), [math]::Round($_.lat, 5)) })
  return (Simplify $pts $tol)
}
function Kv([string]$v) {   # "220000;132000" -> highest kV as number
  if (-not $v) { return 0 }
  $n = @($v -split '[;,]' | ForEach-Object { $x = 0; if ([double]::TryParse(($_ -replace '[^\d.]', ''), [ref]$x)) { $x } }) | Measure-Object -Maximum
  if (-not $n.Maximum) { return 0 }
  return [math]::Round($n.Maximum / 1000, 1)
}

if ($Only -eq '' -or $Only -eq 'grid') {
  Write-Host 'Power grid...'
  $q = '[out:json][timeout:180];area["ISO3166-1"="NP"][admin_level=2]->.np;(way["power"="line"](area.np);way["power"="minor_line"](area.np);way["power"="cable"](area.np););out tags geom;(node["power"="substation"](area.np);way["power"="substation"](area.np););out tags center;'
  $res = Get-Overpass 'osm_grid' $q
  $lines = New-Object System.Collections.ArrayList; $subs = New-Object System.Collections.ArrayList
  foreach ($e in $res.elements) {
    $t = $e.tags
    if ($e.type -eq 'way' -and $e.geometry) {
      [void]$lines.Add([ordered]@{ kv = (Kv $t.voltage); n = "$($t.name)"; o = "$($t.operator)"; p = "$($t.power)"; c = "$($t.circuits)"; g = (Line $e.geometry 0.0003) })
    } else {
      $lat = if ($e.center) { $e.center.lat } else { $e.lat }; $lon = if ($e.center) { $e.center.lon } else { $e.lon }
      if ($lat) { [void]$subs.Add([ordered]@{ kv = (Kv $t.voltage); n = "$($t.name)"; o = "$($t.operator)"; x = [math]::Round($lon, 5); y = [math]::Round($lat, 5) }) }
    }
  }
  $json = [ordered]@{ source = 'OpenStreetMap contributors (ODbL), via Overpass API'; fetched = (Get-Date -Format 'yyyy-MM-dd'); lines = $lines; subs = $subs } | ConvertTo-Json -Depth 6 -Compress
  [IO.File]::WriteAllText((Join-Path $dir 'grid.js'), "window.GRID=$json;", $utf8)
  Write-Host ("  {0} lines, {1} substations, {2:N0} KB" -f $lines.Count, $subs.Count, ((Get-Item (Join-Path $dir 'grid.js')).Length / 1KB))
}

function Join-Rings($ways) {   # $ways: list of point lists -> closed rings (greedy end-to-end join)
  $left = New-Object System.Collections.ArrayList; foreach ($w in $ways) { if ($w.Count -ge 2) { [void]$left.Add([System.Collections.ArrayList]@($w)) } }
  $rings = New-Object System.Collections.ArrayList
  $key = { param($p) "$($p[0]),$($p[1])" }
  while ($left.Count) {
    $cur = $left[0]; $left.RemoveAt(0)
    $guard = 0
    while ((& $key $cur[0]) -ne (& $key $cur[$cur.Count - 1]) -and $guard -lt 5000) {
      $guard++; $endK = & $key $cur[$cur.Count - 1]; $found = $false
      for ($i = 0; $i -lt $left.Count; $i++) {
        $w = $left[$i]
        if ((& $key $w[0]) -eq $endK) { $cur.AddRange($w.GetRange(1, $w.Count - 1)); $found = $true }
        elseif ((& $key $w[$w.Count - 1]) -eq $endK) { $r = $w.Clone(); $r.Reverse(); $cur.AddRange($r.GetRange(1, $r.Count - 1)); $found = $true }
        if ($found) { $left.RemoveAt($i); break }
      }
      if (-not $found) { break }   # unclosed (clipped or broken relation): keep as-is, the browser closes it
    }
    if ($cur.Count -ge 4) { [void]$rings.Add($cur) }
  }
  return ,$rings
}

if ($Only -eq '' -or $Only -eq 'protected') {
  Write-Host 'Protected areas...'
  $q = '[out:json][timeout:240];area["ISO3166-1"="NP"][admin_level=2]->.np;(relation["boundary"~"^(national_park|protected_area)$"](area.np);way["boundary"~"^(national_park|protected_area)$"](area.np);relation["leisure"="nature_reserve"](area.np);way["leisure"="nature_reserve"](area.np););out body geom;'
  $res = Get-Overpass 'osm_protected' $q
  $pa = New-Object System.Collections.ArrayList
  foreach ($e in $res.elements) {
    $t = $e.tags
    $ways = New-Object System.Collections.ArrayList
    if ($e.type -eq 'way' -and $e.geometry) { [void]$ways.Add(@($e.geometry | ForEach-Object { ,@([math]::Round($_.lon, 5), [math]::Round($_.lat, 5)) })) }
    elseif ($e.type -eq 'relation') {
      foreach ($m in $e.members) { if ($m.type -eq 'way' -and $m.geometry -and $m.role -ne 'subarea') { [void]$ways.Add(@($m.geometry | ForEach-Object { ,@([math]::Round($_.lon, 5), [math]::Round($_.lat, 5)) })) } }
    }
    $rings = Join-Rings $ways
    if (-not $rings.Count) { continue }
    $g = @($rings | ForEach-Object { ,(Simplify $_ 0.0003) } | Where-Object { $_.Count -ge 4 })
    if (-not $g.Count) { continue }
    [void]$pa.Add([ordered]@{ id = "$($e.type[0])$($e.id)"; n = "$(if ($t.'name:en') { $t.'name:en' } else { $t.name })"; ne = "$($t.'name:ne')"; b = "$($t.boundary)$(if($t.leisure){' '+$t.leisure})"; pc = "$($t.protect_class)"; pt = "$($t.protection_title)"; ds = "$($t.designation)"; op = "$($t.operator)"; g = $g })
  }
  $json = [ordered]@{ source = 'OpenStreetMap contributors (ODbL), via Overpass API'; fetched = (Get-Date -Format 'yyyy-MM-dd'); areas = $pa } | ConvertTo-Json -Depth 7 -Compress
  [IO.File]::WriteAllText((Join-Path $dir 'protected.js'), "window.PROTECTED=$json;", $utf8)
  Write-Host ("  {0} protected areas, {1:N0} KB" -f $pa.Count, ((Get-Item (Join-Path $dir 'protected.js')).Length / 1KB))
}

if ($Only -eq '' -or $Only -eq 'rivers') {
  Write-Host 'Rivers...'
  $q = '[out:json][timeout:240];area["ISO3166-1"="NP"][admin_level=2]->.np;way["waterway"="river"](area.np);out tags geom;'
  $res = Get-Overpass 'osm_rivers' $q
  $rv = New-Object System.Collections.ArrayList
  foreach ($e in $res.elements) {
    if (-not $e.geometry) { continue }
    $t = $e.tags
    [void]$rv.Add([ordered]@{ n = "$($t.name)"; ne = "$($t.'name:ne')"; g = (Line $e.geometry 0.0004) })
  }
  $json = [ordered]@{ source = 'OpenStreetMap contributors (ODbL), via Overpass API'; fetched = (Get-Date -Format 'yyyy-MM-dd'); rivers = $rv } | ConvertTo-Json -Depth 5 -Compress
  [IO.File]::WriteAllText((Join-Path $dir 'rivers.js'), "window.RIVERS=$json;", $utf8)
  Write-Host ("  {0} river ways, {1:N0} KB" -f $rv.Count, ((Get-Item (Join-Path $dir 'rivers.js')).Length / 1KB))
}
