# Nepal hydropower licence map (MVP)

DoED licence boundaries, transformed correctly from **Nepal 1981 / Everest 1830 (EPSG:6207)** to **WGS84**
using **EPSG:6208** geocentric translations (Δx 293.17, Δy 726.18, Δz 245.36 m), the same parameters used in the topo-sheet check.

## Files
| File | What it does |
|---|---|
| `scrape_doed.ps1` | Downloads 13 DoED hydro tables (survey/generation licences, applications, operating plants, 4 cancelled lists) → `data/licenses.json` + `data/licenses.js`. Retries, caches each page in `data/cache/`, and keeps the previous records for a page DoED refuses to serve |
| `data/ibn.json` | Investment Board Nepal projects, transcribed by hand from the scanned IBN letter on DoED (2081-09-01), with notes on errors in the letter |
| `merge_ibn.ps1` | Tags the matching DoED records as IBN projects and adds the 3 IBN-only boxes; run automatically by the scraper |
| `index.html` | The map portal (Leaflet + proj4js) |
| `fetch_osm.ps1` | Downloads Nepal rivers, power lines, substations and protected areas from OpenStreetMap (Overpass API) → `data/rivers.js`, `data/grid.js`, `data/protected.js` (`-Only` grid, rivers or protected to refresh one) (data © OpenStreetMap contributors, ODbL) |
| `serve.ps1` | Tiny local web server (http://127.0.0.1:8765) |
| `register_daily_check.ps1` | Registers a Windows scheduled task that runs the scraper every day (07:30 by default, or as soon as the PC is back on). `-At 18:00` changes the time, `-Remove` deletes the task |
| `data/changes.json`, `data/update_log.txt` | Result of each check: new, removed and changed licences; one log line per run. `data/last_run.txt` holds the last scheduled run's full output |

## Run
```powershell
powershell -ExecutionPolicy Bypass -File scrape_doed.ps1   # refresh data from DoED
powershell -ExecutionPolicy Bypass -File serve.ps1         # then open http://127.0.0.1:8765
```

## Features
- 1,296 licence boxes in 5 categories on satellite, topographic and street basemaps
- Toggle to show the uncorrected (raw-as-WGS84) boxes next to the corrected ones
- Per-licence popup: details, correction in metres, original DoED DMS, WGS84 corners, MUTM (81/84/87) corners
- Overlap list for every licence, plus "check an area": click two corners to list every licence it touches
- Search, category filter, sort; export of the filtered set as GeoJSON or KML (WGS84)
- Data issues list (records with missing or likely mistyped coordinates are kept off the map)
- Shareable link to a licence (`#<id>` in the URL)
- Rivers, transmission lines (coloured by voltage) and substations as layers (off by default, marked unofficial: OpenStreetMap, not a government source); each licence popup shows the nearest substation and nearest ≥132 kV line with straight-line distance
- Protected areas (national parks, conservation areas, wildlife/hunting reserves; OSM, unofficial, buffer zones mostly not mapped) as a layer, off by default; each popup says which protected area the licence box falls in and roughly what share of the box is inside
- Cancelled licences and applications (off by default, drawn dotted)
- IBN-facilitated projects: "IBN only" filter, IBN status and remarks in the popup
- Per-licence download in KML, GeoJSON or CSV, as **corrected** (WGS84, global) or **uncorrected** (Nepal 1981 / Everest 1830, local, as DoED publishes it; the CSV adds MUTM)
- Daily automatic DoED check: licences that appear are marked NEW for 30 days, with a "new in the last 30 days" filter and a "DoED updates" panel listing what was added, removed or changed on each check. A page that fails to load, or comes back empty or half-size, keeps the previous data instead of being reported as removals
- Light, minimal layout: short popup with a **Details** panel for everything else; the legend (collapsed by default) is the layer switcher with tick boxes per category; filters and list in a sidebar that opens from the ☰ button
- **Project check page**: the **Project check ↗** button in every licence popup opens that licence in a new tab (`index.html?project=<id>`): details on the left, map in the middle, tools on the right. "Inside this licence" lists box size, ground elevation range and each mapped river in the box with riverbed top/bottom elevation and drop (spikes removed by forcing the riverbed to fall downstream), a "Use as H and P" button, and the discharge the licensed MW would need at that drop
- **Cross-section** tab: click points to draw a line (dam or weir axis, headrace, penstock route); ground profile with distance, elevation, vertical exaggeration, where the line crosses mapped rivers, hover to see the spot on the map, a water or crest level giving the width and depth of the section below it, and CSV/KML/GeoJSON download
- **Project check** tools (also from the header button on the main map):
  - place a tentative headworks (H) and powerhouse (P); points snap to the nearest OSM river within 300 m and can be dragged
  - elevation of each point (editable, to use a surveyed or topo-map value), gross head, straight-line and river distance, river gradient and a river profile traced from the DEM
  - power estimate P = 9.81 × Q × net head × efficiency from a design discharge you enter (head loss and efficiency adjustable), or one taken from the flow estimate below
  - river flow at the catchment outlet, two ways:
    - **area-ratio from a gauging station**: enter a DHM station's catchment area, its 12 mean monthly flows and, optionally, its flow-duration curve; the site gets Q × (A_site / A_station)^n, plus Q at any exceedance (default Q40), with a "Use as design Q" button that fills in the power estimate. Inputs are remembered in that browser
    - **WECS/DHM (1990)** regional method for ungauged sites (`data/wecs_dhm.js`, coefficients from the Civil Works Guidelines for Micro-Hydropower in Nepal, Appendix A, cross-checked with the MIT-licensed nepalHydro package; reproduces all 26 values of the guideline's Solu Khola worked example). Basin area and the areas below 5,000 m and 3,000 m come from the catchment; the monsoon wetness index fills in automatically from June–September rainfall at the outlet (`data/mwi.js`: WorldClim 2.1, 1970–2000, CC BY 4.0, cut to Nepal and its upstream basins; mean of the 3 × 3 cells, about 14 km, around the outlet; gives 1,511 mm for the guideline's Solu Khola catchment against 1,500; a basin average gave only 956, so the map value is evidently read at the site). The value can be typed over with a reading from the MWI map, and "Use estimate" restores it. WorldClim reads low in the wettest areas, about a quarter low around Pokhara. Gives mean monthly flows, the flow-duration curve (Q0–Q100, design Q at any exceedance) and flood peaks Q2–Q100. Q80 uses the form that reproduces the worked example, because the printed equation is garbled. Warnings when more than 30% of the basin is above 5,000 m (the equations disagree) or less than 20% is below 3,000 m (flood peaks too low)
  - if the elevation model misses the gorge floor and a point on a mapped river drains almost nothing, the catchment outlet is moved to the main flow line up to 700 m away, with a note to check it
  - catchment above the headworks or any clicked point: outline, area, mean elevation, share above 3,000 m and 5,000 m, active licences upstream, protected areas inside; download as GeoJSON/KML, points and results as CSV
  - elevations come from AWS Terrain Tiles (SRTM-based, ~30 m); catchments are computed in the browser (priority-flood routing), first coarsely over ~830 km to find the full extent, then at the finest detail that holds it. Checks: Upper Tamakoshi intake 1,762 km² (published ~1,745 km²); Karnali at Chisapani 45,663 km² (published ~42,900–45,300 km²); Upper Tamakoshi riverbed head 775–789 m (published gross head 822 m, from reservoir level)

## Known limits
- Project check elevations: SRTM often misses the floor of narrow gorges (at Lamabagar it reads hundreds of metres too high a few hundred metres upstream of the dam); the tool warns on steep ground and lets you type a surveyed elevation. Large basins (over 3,000 km²) are outlined from coarser cells (about 5–10%).
- DoED publishes each licence as a lat/long box, so boundaries are rectangles.
- "Validity passed" uses an approximate AD→BS conversion.
- Not an official DoED record.
- The daily check runs on this PC only: it needs the PC on (it catches up when it next starts) and internet access.

## Hosting online (GitHub Pages + GitHub Actions)
The site is static, so GitHub Pages serves it as is. Two workflows in `.github/workflows/` keep the data current without any PC being on:

| Workflow | When | What |
|---|---|---|
| `daily-doed-check.yml` | Every day 07:30 Nepal time, or "Run workflow" | Runs `scrape_doed.ps1`, commits new/removed/changed licences; Pages republishes |
| `monthly-osm-refresh.yml` | 1st of each month, or "Run workflow" | Runs `fetch_osm.ps1` for the unofficial OpenStreetMap layers |

One-time setup on GitHub:
1. Create a **public** repository and push this folder to it (`main` branch).
2. **Settings → Pages**: Source "Deploy from a branch", branch `main`, folder `/ (root)`. The URL appears there after a minute.
3. **Settings → Actions → General → Workflow permissions**: "Read and write permissions" (lets the daily check commit).
4. **Actions → Daily DoED check → Run workflow** once to confirm DoED answers GitHub's servers. If every page shows "failed", DoED is blocking non-Nepal traffic: keep the local scheduled task instead (`register_daily_check.ps1`) and push from the office PC.

Once the online check works, remove the local task so the two don't diverge: `powershell -ExecutionPolicy Bypass -File register_daily_check.ps1 -Remove`.
