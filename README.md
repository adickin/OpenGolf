# OpenGolfTrak

> Open source golf tracking app for iOS + Apple Watch, powered by [OpenStreetMap](https://www.openstreetmap.org/).

No paid APIs. No accounts. No backend. All course data from OSM, all scores on your device.

---

## Features

- 📍 **Find nearby courses** — searches OpenStreetMap for golf courses near you
- 🗺️ **Course map** — satellite view with fairways, greens, and hole lines overlaid from OSM data
- 📏 **Distance to green** — live GPS distance on your iPhone and Apple Watch
- ✏️ **Score tracking** — enter scores on your iPhone or Watch; history per course
- ⌚ **Watch companion** — start the round on your iPhone, then use your Watch on the course

## Requirements

- iOS 17+
- watchOS 10+ (Apple Watch Series 4 or later for GPS)
- Xcode 16+

## Getting Started

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen):
   ```bash
   brew install xcodegen
   ```

2. Clone and generate the project:
   ```bash
   git clone https://github.com/opengolftrak/OpenGolfTrak.git
   cd OpenGolfTrak
   xcodegen generate
   open OpenGolfTrak.xcodeproj
   ```

3. Select the `OpenGolfTrak` scheme and run on a device or simulator.

## Data Source

Course data comes from the [Overpass API](https://wiki.openstreetmap.org/wiki/Overpass_API), a free public query interface for OpenStreetMap. No API key is required.

**© OpenStreetMap contributors** — data is available under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/).

If you notice missing or incorrect course data, you can [edit it on OpenStreetMap](https://www.openstreetmap.org/) directly — your improvements will appear in the app automatically. For golf-specific editing (tees, greens, fairways, hole layouts), [Fairway Mapper](https://www.fairwaymapper.com/) provides a purpose-built editor on top of the same OSM data.

## Architecture

See [OpenGolfTrakDesign.md](OpenGolfTrakDesign.md) for the full design document and implementation plan.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT — see [LICENSE](LICENSE).
