# OpenGolfTrak — Claude Instructions

## Project Overview
Open source iOS + Apple Watch golf tracking app using OpenStreetMap data.
No paid APIs, no backend. All data cached locally via SwiftData.

---

## Querying OSM Data (Overpass API)

Use `WebFetch` with a GET request to query OSM data during debugging.

**Base URL:** `https://overpass-api.de/api/interpreter?data=<query>`

URL-encode spaces as `%20`, quotes as `%22`, `=` as `%3D` where needed.

### Common query patterns

**Find a course by name (way or relation):**
```
https://overpass-api.de/api/interpreter?data=[out:json];(way["leisure"="golf_course"]["name"~"CourseName",i];relation["leisure"="golf_course"]["name"~"CourseName",i];);out%20center%20tags;
```

**Find courses near a coordinate:**
```
https://overpass-api.de/api/interpreter?data=[out:json];(way["leisure"="golf_course"](around:5000,51.0450,-114.1300);relation["leisure"="golf_course"](around:5000,51.0450,-114.1300););out%20center%20tags;
```

**Fetch all holes near a coordinate:**
```
https://overpass-api.de/api/interpreter?data=[out:json];way["golf"="hole"](around:2000,51.0455,-114.1266);out%20geom%20tags;
```

**Fetch specific way or relation by ID:**
```
https://overpass-api.de/api/interpreter?data=[out:json];way(163836030);out%20geom%20tags;
https://overpass-api.de/api/interpreter?data=[out:json];relation(2185967);out%20geom%20tags;
```

**Fetch features around a course center (what the app does):**
```
https://overpass-api.de/api/interpreter?data=[out:json];(way["golf"](around:1500,51.0455,-114.1266);node["golf"](around:1500,51.0455,-114.1266););out%20geom%20tags;
```

### Important OSM facts for golf courses
- Courses can be stored as `way` OR `relation` (multipolygon) — always query both
- `golf=hole` ways run tee (first node) → green (last node)
- `golf=green/fairway/bunker/tee` are polygon ways
- `golf=cartpath` is a polyline way
- `golf=clubhouse` can be a `node` (point) or `way` (building polygon)
- `golf=driving_range` is a polygon way
- Relation boundaries come from `members[role="outer"]` geometry, not the relation element itself

---

## Building the App

**Always use the `OpenGolfTrak-iOS` scheme** — it skips the Watch embed so watchOS runtime is not required.

```bash
xcodebuild -scheme OpenGolfTrak-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  build 2>&1 | grep -E "error:|warning:|BUILD"
```

To regenerate the `.xcodeproj` from `project.yml` (if needed):
```bash
xcodegen generate
```

---

## Running in the Simulator

### Full flow: build → install → launch → screenshot

**1. Boot the simulator (if not already running):**
```bash
xcrun simctl boot "iPhone 16"
```

**2. Get the built app path:**
```bash
APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData/OpenGolfTrak-*/Build/Products/Debug-iphonesimulator -name "OpenGolfTrak.app" -maxdepth 1 | head -1)
```

**3. Install and launch:**
```bash
xcrun simctl install booted "$APP_PATH"
xcrun simctl launch booted com.opengolftrak.app
```

**4. Take a screenshot:**
```bash
sleep 3 && xcrun simctl io booted screenshot /tmp/screenshot.png
```

### After a SwiftData schema change (new/removed model fields)
Must uninstall the app to clear the old store before reinstalling:
```bash
xcrun simctl uninstall booted com.opengolftrak.app
```

---

## Key Files

| File | Purpose |
|------|---------|
| `project.yml` | XcodeGen config — edit this, not `.xcodeproj` |
| `OpenGolfTrak/Models/GolfCourse.swift` | SwiftData model for a course |
| `OpenGolfTrak/Models/GolfHole.swift` | SwiftData model for a hole |
| `OpenGolfTrak/Models/CourseFeature.swift` | SwiftData model for map features |
| `OpenGolfTrak/Services/OverpassService.swift` | Raw Overpass API queries |
| `OpenGolfTrak/Services/CourseRepository.swift` | Cache + parse logic |
| `OpenGolfTrak/Features/CourseDiscovery/CourseMapView.swift` | Map rendering |

---

## Gotchas

- **SourceKit errors in diagnostics** are often stale/indexer lag — always do a real `xcodebuild` to confirm actual compiler errors
- **SwiftData schema changes** require `xcrun simctl uninstall` to avoid crash on launch
- **Relation courses** (e.g. Shaganappi 18-hole, id `2185967`) need `relation(id)` not `way(id)` for boundary; boundary polygon comes from `members[role="outer"]` geometry
- **Duplicate hole refs** can occur when two overlapping courses (e.g. Valley 9 + 18-hole) are both fetched — `parseHoles` deduplicates by keeping the most complete entry (handicap > par > node count)
- **Bundle ID:** `com.opengolftrak.app`
