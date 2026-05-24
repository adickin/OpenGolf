# OpenGolfTrak — Design & Implementation Plan

> Fully open source golf tracking app for iOS + Apple Watch, powered by OpenStreetMap data.

---

## Table of Contents
1. [Project Overview](#1-project-overview)
2. [Architecture](#2-architecture)
3. [Tech Stack](#3-tech-stack)
4. [Data Models](#4-data-models)
5. [OSM Data Strategy](#5-osm-data-strategy)
6. [Phases & Tasks](#6-phases--tasks)
7. [Key Technical Decisions](#7-key-technical-decisions)
8. [Open Source Setup](#8-open-source-setup)

---

## 1. Project Overview

OpenGolfTrak is a fully open source iOS + Apple Watch golf tracking app. It uses OpenStreetMap (OSM) as its sole source of course data — no paid APIs, no accounts, no commercial dependencies.

### Core Features
| Feature | Platform |
|---|---|
| Find nearby golf courses | iOS |
| View course map with holes, fairways, greens | iOS |
| Distance to green (current hole) | iOS + Watch |
| Score entry per hole | iOS + Watch |
| Round summary & history | iOS |
| Auto hole detection (GPS-based) | iOS + Watch |

### Guiding Principles
- **Zero cost to run** — no backend, no paid APIs
- **Fully open source** — MIT licensed
- **OSM-first** — all course data from OpenStreetMap, cached locally
- **iPhone starts the round** — iOS app is used to select the course and start the round, which pushes data to the Watch
- **Watch records on the wrist** — once a round is started, the Watch handles distance and score entry; phone can stay in the cart
- **Privacy** — no user accounts, all data stays on device

---

## 2. Architecture

```
┌─────────────────────────────────────────────────────────┐
│                      iOS App                            │
│  ┌──────────────┐  ┌──────────────┐  ┌───────────────┐ │
│  │  Course      │  │   Round /    │  │   Map         │ │
│  │  Discovery   │  │   Scoring    │  │   View        │ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬────────┘ │
│         │                 │                  │          │
│  ┌──────▼─────────────────▼──────────────────▼────────┐ │
│  │                  App Services Layer                 │ │
│  │  OverpassService │ LocationService │ RoundService   │ │
│  └──────┬──────────────────────────────────────────────┘ │
│         │                                               │
│  ┌──────▼──────────────────────────────────────────────┐ │
│  │              SwiftData (Local Cache)                │ │
│  │   GolfCourse │ GolfHole │ Round │ HoleScore         │ │
│  └─────────────────────────────────────────────────────┘ │
└─────────────────────────┬───────────────────────────────┘
                          │ WatchConnectivity
┌─────────────────────────▼───────────────────────────────┐
│                    watchOS App                          │
│  ┌──────────────┐  ┌──────────────┐  ┌───────────────┐ │
│  │  Distance    │  │   Score      │  │   Hole        │ │
│  │  to Green    │  │   Entry      │  │   Overview    │ │
│  └──────────────┘  └──────────────┘  └───────────────┘ │
│                                                         │
│  Watch GPS (Core Location) — phone stays in cart        │
└─────────────────────────────────────────────────────────┘
                          │
┌─────────────────────────▼───────────────────────────────┐
│              Overpass API (OpenStreetMap)                │
│    overpass-api.de  │  overpass.kumi.systems (fallback)  │
└─────────────────────────────────────────────────────────┘
```

---

## 3. Tech Stack

| Layer | Technology | Reason |
|---|---|---|
| iOS UI | SwiftUI | Native, modern, watchOS shared components |
| Watch UI | SwiftUI (watchOS) | Shared code with iOS where possible |
| Data persistence | SwiftData | Native, no dependencies, iCloud sync ready |
| Maps | MapKit | Best satellite imagery for golf; overlays for OSM data |
| Location | Core Location | GPS on both iPhone and Watch |
| Phone↔Watch | WatchConnectivity | Course data push, score sync |
| Course data | Overpass API (OSM) | Free, open, no key required |
| Networking | URLSession (async/await) | No third-party dependencies |
| Testing | Swift Testing | Native test framework |
| CI | GitHub Actions | Free for open source |

**No third-party dependencies.** Everything is Apple frameworks or open standards.

---

## 4. Data Models

### SwiftData Models

```swift
// A golf course fetched from OSM
@Model class GolfCourse {
    var osmWayId: Int64
    var name: String
    var address: String?
    var phone: String?
    var website: String?
    var operator: String?
    var centerLat: Double
    var centerLon: Double
    var boundaryCoords: [CLLocationCoordinate2D]  // course outline polygon
    var holes: [GolfHole]
    var lastFetchedAt: Date
}

// A single hole on a course
@Model class GolfHole {
    var osmWayId: Int64
    var ref: Int           // hole number (1–18)
    var par: Int?
    var handicap: Int?
    var teeLat: Double     // start of hole way = tee position
    var teeLon: Double
    var greenLat: Double   // end of hole way = green center
    var greenLon: Double
    var course: GolfCourse
}

// A round of golf
@Model class Round {
    var id: UUID
    var course: GolfCourse          // ← link to course enables per-course history queries
    var startedAt: Date
    var completedAt: Date?
    var scores: [HoleScore]

    // Computed — derived from scores at query time
    var totalStrokes: Int { scores.reduce(0) { $0 + $1.strokes } }
    var totalPutts: Int  { scores.compactMap(\.putts).reduce(0, +) }
    var totalToPar: Int  { scores.compactMap { s in
        guard let par = s.hole.par else { return nil }
        return s.strokes - par
    }.reduce(0, +) }
}

// Score for a single hole
@Model class HoleScore {
    var hole: GolfHole
    var strokes: Int
    var putts: Int?
    var round: Round
}
```

### OSM → App Mapping

| OSM Tag | App Field | Notes |
|---|---|---|
| `way` with `leisure=golf_course` | `GolfCourse` | Course boundary + metadata |
| `way` with `golf=hole` | `GolfHole` | First node = tee, last node = green |
| `golf=hole` → `ref` | `GolfHole.ref` | Hole number |
| `golf=hole` → `par` | `GolfHole.par` | Par value |
| `golf=hole` → `handicap` | `GolfHole.handicap` | Stroke index |
| `way` center coords | `GolfCourse.center` | For map pins in search |

---

## 5. OSM Data Strategy

### Overpass Queries

**1. Nearby course search (on app launch / location update)**
```
[out:json];
way["leisure"="golf_course"](around:50000,{LAT},{LON});
out tags center;
```
- Returns name + center coords only (lightweight)
- Used to populate the "nearby courses" list
- Refresh: on first launch + user-triggered

**2. Full course detail (on course selection)**
```
[out:json];
(
  way(OSM_WAY_ID);
  way["golf"](poly:"{BOUNDARY_COORDS}");
  node["golf"](poly:"{BOUNDARY_COORDS}");
);
out geom tags;
```
- Returns full geometry for holes, greens, fairways, tees
- Triggers once per course, result cached in SwiftData
- Spatial filter using the course boundary polygon ensures
  no data from adjacent courses leaks in

**3. Name search**
```
[out:json];
way["leisure"="golf_course"]["name"~"{QUERY}",i](around:200000,{LAT},{LON});
out tags center;
```

### Caching Policy
| Data | Cache Duration | Invalidation |
|---|---|---|
| Nearby course list | 24 hours | Manual refresh |
| Full course detail | 30 days | Manual refresh |
| Hole geometry | Permanent until refresh | Manual refresh |

### Fallback Servers
1. `https://overpass-api.de/api/interpreter` (primary)
2. `https://overpass.kumi.systems/api/interpreter` (fallback)
3. `https://overpass.openstreetmap.fr/api/interpreter` (tertiary)

### Attribution (ODbL Requirement)
Display on map screen and in Settings:
> © OpenStreetMap contributors

---

## 6. Phases & Tasks

---

### Phase 1 — Foundation
> Xcode project, core models, OSM service, GPS. No UI beyond placeholders.

#### 1.1 Xcode Project Setup
- [x] Create Xcode project with iOS + watchOS targets
- [x] Configure deployment targets (iOS 17+, watchOS 10+)
- [x] Add watchOS companion app target
- [x] Set up SwiftData container shared between targets
- [x] Configure WatchConnectivity session skeleton
- [x] Add GitHub Actions CI workflow (build + test)
- [x] Create `.gitignore`, `LICENSE` (MIT), `README.md`

#### 1.2 Core Data Models
- [x] Define `GolfCourse` SwiftData model
- [x] Define `GolfHole` SwiftData model
- [x] Define `Round` SwiftData model
- [x] Define `HoleScore` SwiftData model
- [x] Write unit tests for model relationships
- [x] Write unit tests for computed properties (totalStrokes, toPar)

#### 1.3 Overpass API Service
- [x] Create `OverpassService` with async/await URLSession
- [x] Implement multi-server fallback logic
- [x] Implement nearby courses query (by radius)
- [x] Implement full course detail query (by OSM way ID + boundary)
- [x] Implement name search query
- [x] Write OSM JSON → SwiftData model parser
- [x] Handle spatial containment (filter holes to course boundary)
- [x] Write unit tests with mocked Overpass responses
- [x] Add proper error types (`OverpassError`)

#### 1.4 Location Service
- [x] Create `LocationService` wrapping Core Location
- [x] Request `whenInUse` authorization (iOS)
- [x] Request location authorization (watchOS)
- [x] Expose current location as `AsyncStream<CLLocation>`
- [x] Implement distance calculation (CLLocation → GolfHole green)
- [x] Write unit tests for distance calculation

---

### Phase 2 — Course Discovery (iOS)
> Users can find, browse, and view courses on a map.

#### 2.1 Nearby Courses Screen
- [x] `CourseListView` — scrollable list of nearby courses
- [x] Show course name, distance from user, hole count
- [x] Pull-to-refresh triggers new Overpass fetch
- [x] Search bar for name-based search
- [x] Loading / empty / error states
- [x] Filter out driving ranges and disc golf (tag check)

#### 2.2 Course Map View
- [x] `CourseMapView` using MapKit
- [x] Display satellite imagery (MapKit `.hybrid` style)
- [x] Overlay course boundary polygon
- [x] Overlay fairway polygons (green fill, low opacity)
- [x] Overlay green polygons (brighter green)
- [x] Overlay bunker polygons (sand color)
- [x] Overlay hole centerlines (tee → green) as dashed lines
- [x] Hole number + par annotation at each green
- [x] Animate map camera to course bounds on load

#### 2.3 Course Detail Screen
- [x] `CourseDetailView` — header + hole-by-hole list
- [x] Show course name, address, phone, website
- [x] Hole scorecard table (hole #, par, handicap)
- [x] "Start Round" button (wired in Phase 3)
- [x] Trigger full Overpass fetch if not cached
- [x] "Refresh course data" option

#### 2.4 Local Cache Layer
- [x] `CourseRepository` — single source of truth, checks cache before network
- [x] Cache expiry logic (24h list, 30d detail)
- [x] `CourseFeature` model for map overlays (fairways, greens, bunkers)
- [x] Background prefetch for nearby courses on app foreground

---

### Phase 3 — Distance to Green
> Core GPS feature. Works on iPhone and standalone on Watch.

#### 3.1 Active Round State
- [ ] `RoundSession` observable — holds current course, current hole, live GPS
- [ ] Auto-detect current hole from GPS position (closest tee box)
- [ ] Auto-advance hole when user is near green + moves away
- [ ] Manual hole selection override
- [ ] Persist session state (survive app backgrounding)

#### 3.2 iOS Distance View
- [ ] Large distance display (yards / metres toggle)
- [ ] Current hole number + par
- [ ] Previous / next hole buttons
- [ ] Mini course map with current position dot
- [ ] Distance updates live as user walks

#### 3.3 watchOS Distance View
- [ ] Full-screen distance display (large font, easy to read in sunlight)
- [ ] Hole number + par
- [ ] Swipe left/right to change hole manually
- [ ] Digital Crown → change hole
- [ ] Use Watch GPS for distance calculations (wrist-worn = best position)
- [ ] Complication for watch face (current distance)

#### 3.4 iPhone ↔ Watch Sync
- [ ] iOS "Start Round" pushes course + hole data to Watch via `WatchConnectivity`
- [ ] Watch receives data and holds it in memory for the duration of the round
- [ ] Watch uses its own GPS once round is active (phone can be in cart, BT range)
- [ ] Score sync: Watch → iPhone continuously via `WatchConnectivity` as scores are entered
- [ ] On round end: final sync ensures iPhone has complete scorecard before Watch clears session

---

### Phase 4 — Score Tracking
> Enter and view scores on both devices.

#### 4.1 iOS Score Entry
- [ ] `ScorecardView` — live scorecard during round
- [ ] Tap hole row → `HoleScoreEntryView` (strokes + putts)
- [ ] +/- stepper with haptic feedback
- [ ] Running total vs par displayed
- [ ] Auto-save on every change (SwiftData)

#### 4.2 watchOS Score Entry
- [ ] After each hole: prompt to enter score on Watch
- [ ] Stepper view (Digital Crown or +/- buttons)
- [ ] Enter strokes → optionally enter putts
- [ ] Confirm → sync to iPhone
- [ ] Show running total on Watch

#### 4.3 Round Completion
- [ ] "Finish Round" action (iOS + Watch)
- [ ] Round summary screen: total strokes, vs par, per-hole breakdown
- [ ] Save completed round to SwiftData
- [ ] Share sheet (screenshot of scorecard)

#### 4.4 Round History

**Data shape** — every `Round` has a `course` relationship, so per-course history is a simple SwiftData predicate:
```swift
#Predicate<Round> { $0.course.osmWayId == courseId }
```

**`HistoryView` (top level)**
- [ ] List of all courses the user has played, sorted by most recent round
- [ ] Each course row shows: course name, number of rounds played, best score, last played date
- [ ] Tap course → `CourseHistoryView`

**`CourseHistoryView` (per-course)**
- [ ] Header: course name, total rounds played, personal best, scoring average
- [ ] List of every round at that course, newest first
- [ ] Each round row: date, total strokes, score vs par (e.g. +4, -1, E)
- [ ] Tap round → `RoundDetailView`

**`RoundDetailView` (single round)**
- [ ] Full hole-by-hole scorecard (hole #, par, strokes, putts, vs par)
- [ ] Running total column
- [ ] Round summary footer: total strokes, total putts, score vs par
- [ ] Share sheet (image of scorecard)
- [ ] Delete round (with confirmation)

**Per-course stats (shown in `CourseHistoryView` header)**
- [ ] Personal best score + date
- [ ] Scoring average (mean strokes over all rounds)
- [ ] Average score vs par
- [ ] Best score per hole (across all rounds at that course)
- [ ] Average strokes per hole (mini bar chart — good visual for seeing your weak holes)

**Cross-course stats (shown in `HistoryView` header or dedicated Stats tab)**
- [ ] Total rounds played (all time)
- [ ] Total holes played
- [ ] Courses played count
- [ ] Overall scoring average vs par

---

### Phase 5 — Polish & Release
> App-store quality, but publishing to open source / TestFlight.

#### 5.1 Settings & Preferences
- [ ] Yards / Metres toggle
- [ ] Auto-advance hole on/off
- [ ] OSM attribution display
- [ ] Clear cache option
- [ ] App version + build number

#### 5.2 Offline Mode
- [ ] Graceful degradation when no internet
- [ ] "Using cached data from X days ago" banner
- [ ] Cannot search new courses offline (clear error message)
- [ ] All in-round features work fully offline

#### 5.3 Accessibility
- [ ] VoiceOver labels on all interactive elements
- [ ] Dynamic Type support
- [ ] High contrast mode check
- [ ] Minimum tap target sizes on Watch

#### 5.4 Performance
- [ ] Overpass response parsing off main thread
- [ ] Map overlay rendering performance (test with 18-hole course)
- [ ] SwiftData fetch optimisation (indexes on osmWayId, centerLat/Lon)
- [ ] Watch app launch time < 2 seconds

#### 5.5 Open Source Hygiene
- [ ] Comprehensive `README.md` with setup instructions
- [ ] `CONTRIBUTING.md` — how to add/fix course data via OSM
- [ ] `CHANGELOG.md`
- [ ] Issue templates (bug, feature, course data issue)
- [ ] Code documentation (DocC comments on public types)

---

## 7. Key Technical Decisions

### Distance to Green vs. Distance to Pin
OSM does not store daily pin positions. The app shows **distance to green center** (the end node of each `golf=hole` way). This is standard practice for free golf GPS apps and is within ~5–15m of the actual pin. Label it "to green" in the UI, not "to pin", to set correct expectations.

### No Backend Required
All data lives on-device in SwiftData. No server to maintain, no costs, no auth. If iCloud sync is desired later, SwiftData + CloudKit is a one-line addition (`ModelConfiguration(cloudKitDatabase: .automatic)`).

### Watch GPS Strategy
The iPhone is required to start a round — the user selects the course and taps "Start Round" in the iOS app, which pushes course and hole data to the Watch via `WatchConnectivity`. Once the round is live, the Watch uses its own GPS (Series 2+) for all distance calculations. The phone can then go in the cart — it just needs to stay within Bluetooth range (~10m) to keep receiving score updates. The Watch is the primary in-round device; the iPhone is the setup and history device.

### Spatial Containment for Hole Assignment
When fetching hole data, use the course boundary polygon to filter results. This prevents holes from adjacent courses leaking into results (as seen with Earl Grey Golf Club appearing near Lakeview). Implementation: point-in-polygon test using `CGPath` or `MKPolygon`.

### Auto Hole Detection Algorithm
```
currentHole = holes.min(by: {
    distance(userLocation, $0.teeCoord) < distance(userLocation, $1.teeCoord)
})
```
Simple nearest-tee approach. Advance to next hole when user is within 30m of a green and then moves > 30m away from it.

---

## 8. Open Source Setup

### Repository Structure
```
OpenGolfTrak/
├── OpenGolfTrak/          # iOS app target
│   ├── App/
│   ├── Features/
│   │   ├── CourseDiscovery/
│   │   ├── ActiveRound/
│   │   ├── Scoring/
│   │   └── History/
│   ├── Services/
│   │   ├── OverpassService.swift
│   │   ├── LocationService.swift
│   │   ├── RoundSession.swift
│   │   └── CourseRepository.swift
│   └── Models/            # SwiftData models
├── OpenGolfTrakWatch/     # watchOS app target
│   └── Features/
├── OpenGolfTrakTests/     # Unit tests
├── OpenGolfTrakUITests/   # UI tests
├── OpenGolfTrakDesign.md  # This file
├── README.md
├── CONTRIBUTING.md
├── CHANGELOG.md
└── LICENSE                # MIT
```

### Phase Milestones for GitHub
| Tag | Milestone |
|---|---|
| `v0.1.0` | Phase 1 complete — data layer working, tests passing |
| `v0.2.0` | Phase 2 complete — course discovery on iOS |
| `v0.3.0` | Phase 3 complete — distance to green on iOS + Watch |
| `v0.4.0` | Phase 4 complete — full score tracking |
| `v1.0.0` | Phase 5 complete — TestFlight / open beta |

---

*Last updated: 2026-05-23*
*OSM data is © OpenStreetMap contributors, available under the Open Database License (ODbL).*
