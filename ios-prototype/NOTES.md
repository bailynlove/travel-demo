# Travelling iOS UI Prototype

Question: Can the existing `ui-design/screens` concepts become a coherent runnable iOS flow in SwiftUI?

This is throwaway prototype code. It uses mock data only and intentionally avoids backend, persistence, authentication, and complex business logic.

## Screen Structure Inspected

- `home`: main travel list. Variants cover a magazine card list, full-width cover feed, and map-first in-progress timeline.
- `create`: new trip setup. Variants cover a structured form, chat-style planning assistant, and map route builder.
- `plan`: generated itinerary. Variants cover daily timeline, map plus itinerary drawer, and magazine-style day article.
- `decide`: in-trip replanning and decision help. Variants cover option comparison, route-diff replanning, and quick floating decision sheet.
- `journal`: post-trip check-in and journal. Variants cover checklist with notes/photos, batch photo classification, and shareable journal editor.
- `watch`: price watch and prediction. Variants cover price prediction detail, watchlist, and low-price calendar.

## Prototype Scope

The SwiftUI demo implements one representative screen per surface:

- Home A
- Create A
- Plan A
- Decide A
- Journal A
- Watch A

Run from Xcode using `ios-prototype/TravellingPrototype.xcodeproj`, or build from the terminal with:

```sh
xcodebuild -project ios-prototype/TravellingPrototype.xcodeproj -scheme TravellingPrototype -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/travelling-ios-prototype build
```

Verdict placeholder: keep/edit/delete after reviewing the flow on-device.

## Productization Step

The prototype now has a small tested core in `Sources/TravellingPrototypeCore`:

- bottom navigation structure
- editable Day 3 itinerary state
- trip-adjustment adoption behavior
- structured adjustment memory events

The sample memory event lives at `Sources/TravellingPrototypeCore/Fixtures/adjustment-memory.sample.json` so future agents can inspect the shape before any real persistence layer exists.
