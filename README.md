# Elevate
Elevate your STANDARD

Elevate is an iOS app for training, nutrition and recovery. It reads data from Apple Health (Apple Watch, iPhone, Fitbit through Google Health) and turns it into a few scores you can act on. It also has its own strength-training logger and food diary. I built it for myself and use it every day; I'm now preparing it for a general audience.

Everything runs on the device: no backend, no account, and the data never leaves the phone.

**Stack:** Swift, SwiftUI, HealthKit, SwiftData, Swift Charts, WidgetKit/ActivityKit, WatchConnectivity · about 25,000 lines of Swift · iPhone app, Apple Watch app, widgets and Live Activity.

## What it does
- **Daily scores.** Sleep, recovery, strain and stress, computed from raw heart rate, HRV, sleep stages and workouts, and compared with the user's own history rather than fixed thresholds.
- **Strength training.** Programs and routines, a live workout session mirrored on the Apple Watch and the Lock Screen, supersets, per-set effort (RIR), and progress charts that detect regressions.
- **Training load.** Acute vs chronic load, cardio and muscular, with fatigue and recovery estimated for each muscle group.
- **Nutrition.** Food diary with barcode search (Open Food Facts), a built-in database of basic foods, and calorie goals that change with the type of day. Entries are written back to Apple Health.

## Engineering highlights
- **Scoring models.** Recovery places today's HRV, resting heart rate, respiration and temperature within the user's history using percentiles and z-scores. Strain accumulates an exponential load from heart rate relative to the user's maximum. I calibrated it over 33 days against a commercial app, with a mean error of about 7 points. Each score degrades gracefully when inputs are missing: a recovery without HRV is shown as "partial" instead of being silently wrong.
- **Training-load model.** Acute (7-day) vs chronic (42-day) load ratio with an optimal band, plus exponential fatigue decay per muscle group with different time constants.
- **Fair progress comparisons.** Loads on different cable stations or machines aren't comparable, so sets are grouped by station. A regression is flagged only when the last two sessions fall more than 2.5% below the median of the previous five. This is a robust rule that ignores a single bad day.
- **Layered architecture.** HealthKit sits behind a protocol-based data layer that is injected through the SwiftUI environment, so every screen runs in previews and tests on mock data. The scoring and load logic is pure Swift, with no UI or HealthKit dependencies.
- **Tests.** About 300 unit tests (Swift Testing) on the algorithms. They use a fixed clock and calendar, include property tests (ranges, monotonicity, edge cases) and characterization tests. UI tests (XCUITest) run against an in-memory database and mock health data, so they can never touch real data.
- **Data safety.** The SwiftData store lives in a shared App Group container, used by the app, its widgets and the Watch, and is kept compatible across versions because it holds real user data. An experimental Google Health integration uses OAuth 2.0 with PKCE, with tokens kept in the Keychain.
- **Process.** Developed in small, reviewed commits, with refactoring kept separate from behavior changes. Large views were split and the data layer extracted without changing behavior, guarded by tests.

## Project structure
| Path | Contents |
|---|---|
| `Elevate/` | iPhone app: screens, `Data/` (data layer and mocks), `Fitness/` (training logic) |
| `Shared/` | Code shared with the widgets (settings) |
| `ElevateWidgets/`, `ElevateWatch Watch App/` | Widgets and Live Activity; Apple Watch app |
| `ElevateTests/`, `ElevateUITests/` | Unit tests and UI tests |
| `design/` | Design system and HTML mockups |
| `docs/FEATURES.md` | Full feature and algorithm reference |

## Running it
Open `Elevate.xcodeproj` in Xcode 16 or later, set your signing team on the Elevate target, and run on a device or simulator. On first launch it asks for Apple Health permissions. A Debug build launched with `-uiTesting` uses an in-memory database and mock health data instead, which is how the UI tests run.
