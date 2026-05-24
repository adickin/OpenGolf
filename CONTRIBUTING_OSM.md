# Contributing Golf Course Data to OpenStreetMap

OpenGolfTrak is powered entirely by OpenStreetMap (OSM) data. If a course
is missing, incomplete, or showing as "Unnamed Golf Course" in the app, you
can fix it directly in OSM and it will appear in the app within minutes.

---

## Tools You'll Need

| Tool | Platform | Best For |
|------|----------|----------|
| [iD Editor](https://www.openstreetmap.org) | Browser | Full edits — adding courses, tracing holes |
| [Every Door](https://every-door.app) | iOS / Android | Quickly adding missing tags to existing features |
| [StreetComplete](https://streetcomplete.app) | Android | Filling in missing tags via simple forms |
| [JOSM](https://josm.openstreetmap.de) | Desktop | Advanced editing, bulk work |

For most golf course work, the **iD browser editor** is the right tool.

---

## Scenario 1 — Course exists but has no name ("Unnamed Golf Course")

This is the most common issue. Someone traced the boundary from satellite
imagery but never added any tags.

1. Go to [openstreetmap.org](https://www.openstreetmap.org) and log in
2. Navigate to the course location and click **Edit**
3. Click the course boundary on the map — it highlights in blue
4. In the left panel, add the missing tags:

```
leisure    = golf_course
name       = Grey Wolf Golf Course      ← the important one
golf       = course
holes      = 18
operator   = Panorama Mountain Resort   ← if applicable
website    = https://...
phone      = +1-250-...
```

5. Save with a changeset comment like:
   *"Add name and tags to Grey Wolf Golf Course, Panorama BC"*

---

## Scenario 2 — Course is split into multiple unnamed ways

When you see 3–4 "Unnamed Golf Course" entries at almost the same location,
someone traced the boundary as separate disconnected ways instead of one
closed polygon or a multipolygon relation.

**The proper fix — create a multipolygon relation:**

1. Open the iD editor and navigate to the course
2. Shift+click to select all the boundary ways
3. Right-click → **Create multipolygon**
4. Add tags to the resulting relation:

```
type       = multipolygon
leisure    = golf_course
name       = Grey Wolf Golf Course
golf       = course
holes      = 18
```

5. Delete the individual `leisure=golf_course` tags from the member ways
   (they live on the relation now, not the ways)
6. Save

---

## Scenario 3 — Course is missing entirely

1. In the iD editor, switch to satellite imagery (background layer)
2. Trace the course boundary by clicking around the perimeter
3. Close the polygon (click the first node again)
4. Tag it:

```
leisure    = golf_course
name       = Course Name
golf       = course
holes      = 18
```

5. Save, then consider adding holes (see below)

---

## Adding Holes (the valuable part for this app)

Holes give the app its per-hole scorecard, distance-to-green, and accurate
hole path on the map. Each hole is a **way** drawn from tee to green.

### How to trace a hole

1. In iD editor, zoom into the first tee
2. Click **Line** (or press `L`)
3. Click the tee box center → click any bend points along the fairway
   (doglegs, etc.) → click the green center to finish
4. Press `Enter` to confirm

### Required tags per hole

```
golf       = hole
ref        = 1          ← hole number, 1–18
par        = 4
```

### Optional but useful

```
handicap   = 7          ← stroke index
name       = Hole 1     ← some courses name their holes
```

### Tips

- The **first node** should be at the tee, the **last node** at the green center —
  the app uses this to calculate distance to green
- Trace intermediate nodes for doglegs so the hole path looks accurate on the map
- Number holes 1–18 continuously even if the course has two loops of 9
- Don't add `leisure=golf_course` to hole ways — just `golf=hole`

---

## Adding Other Features

These all render on the course map in the app.

| Feature | Tag | Type |
|---------|-----|------|
| Putting green | `golf=green` | Polygon |
| Fairway | `golf=fairway` | Polygon |
| Bunker / sand trap | `golf=bunker` | Polygon |
| Tee box | `golf=tee` | Polygon |
| Water hazard | `golf=water_hazard` | Polygon |
| Lateral water hazard | `golf=lateral_water_hazard` | Polygon |
| Driving range | `golf=driving_range` | Polygon |
| Cart path | `golf=cartpath` | Line |
| Clubhouse | `golf=clubhouse` | Node or Polygon |

Trace each feature as a polygon (or line for cart paths) and apply the tag.
The more features mapped, the richer the course map looks in the app.

---

## Verifying Your Edit

1. Save your changeset in OSM
2. Wait ~2 minutes for OSM tile servers to update
3. In the app, navigate to the course and tap the **↻ refresh** button on the
   course detail screen to force a fresh fetch from Overpass
4. The course name, holes, and features should now appear correctly

You can also verify your raw data immediately using Overpass Turbo:
[overpass-turbo.eu](https://overpass-turbo.eu)

Example query to check a course by name:
```
[out:json];
(
  way["leisure"="golf_course"]["name"~"Grey Wolf",i];
  relation["leisure"="golf_course"]["name"~"Grey Wolf",i];
);
out geom tags;
```

---

## OSM Etiquette

- Only map what actually exists on the ground
- Use aerial imagery as a guide, but ground-truth where possible
- Add a clear changeset comment describing what you changed and why
- If unsure about a tag, check the [OSM Golf Wiki](https://wiki.openstreetmap.org/wiki/Tag:leisure%3Dgolf_course)
- All OSM data is licensed [ODbL](https://opendatacommons.org/licenses/odbl/) —
  your contributions are freely shared with everyone
