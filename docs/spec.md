# Breeze v1 Spec

Breeze is a one-handed, AI-forward lifting tracker for iOS.
The core promise: logging a set mid-workout takes one thumb and usually one tap.
Natural language (voice or text) powered by on-device Apple Foundation Models speeds things up further, but the app is fully usable without it.

## Goals

- Log a set with one thumb, right after finishing it.
- Log several sets at once by speaking or typing natural language.
- See at a glance which days you trained, color coded by template.
- Ship on the App Store eventually, starting with TestFlight.

## Non-goals for v1

The data model must not block these, but none of them ship in v1:

- Apple Watch app.
- Cardio and physical therapy activities.
- Rest timer.
- Charts and personal records.
- Importing data from other apps.
- HealthKit writes.
- Muscle groups on exercises.
- Asking questions about history in natural language.
- Localization beyond English.

## Platform and engineering

- Minimum iOS 26.
- SwiftUI, Swift 6 strict concurrency, `@Observable` view models.
- The Xcode project is generated with XcodeGen from `project.yml`.
- Pure domain logic lives in the local Swift package `BreezeKit` so it can be tested with `swift test` without a simulator.
- SwiftData persistence with CloudKit private database sync.
- No backend and no sign-in.
- Unit tests use Swift Testing.
- Main flows are covered by XCUITest.
- SwiftLint and swift-format enforce style.
- GitHub Actions builds and tests on every push.
- A separate on-device evaluation suite of 50 to 100 natural-language phrases with expected parses guards AI parsing quality.
  It runs on a physical device, not in CI, because CI runners cannot run Foundation Models.
- All user-facing strings go through String Catalogs so localization can be added later.

## Data and sync

### Storage

- All user data is stored with SwiftData and synced through the user's iCloud private database.
- If iCloud is unavailable, the app works fully on-device and Settings shows a quiet "Not syncing" notice.
- Sync resumes automatically when iCloud becomes available.
- CloudKit-backed SwiftData forbids unique constraints and requires every property to be optional or defaulted.
  The model is designed around this.

### Exercise catalog

- About 150 built-in exercises ship as a read-only bundled JSON file with stable string IDs.
- The built-in catalog is never copied into SwiftData.
  Copying it would create duplicates across devices because CloudKit cannot enforce uniqueness.
- User data that syncs:
  - Custom exercises: name, equipment type, alternative names, optional weight step override.
  - Extra alternative names and weight step overrides for built-in exercises, stored as overlays keyed by the built-in ID.
- Equipment types: barbell, dumbbell, machine, cable, bodyweight, other.
- Each equipment type has a default weight step, editable in Settings.
- Each exercise can override its weight step.
  The override is stored with the unit it was set in and applies only while the account unit matches that unit.
  In any other unit the exercise uses the equipment default, and the override comes back if the user switches back.

### Units and weights

- One account-wide display unit: pounds (default) or kilograms.
- Every weight is stored internally in kilograms as a full-precision `Double`.
- Weights are converted and rounded to the unit's step only for display, so switching units converts the whole history cleanly.
- Bodyweight exercises store added weight, where 0 means bodyweight only.
- Dumbbell weights are per hand.

### Sets

A set records:

- Weight (kilograms, stored).
- Reps.
- Set type: working (default), warm-up, drop set, to failure.
- RPE (optional): 6 to 10 in half steps, displayed with its reps-in-reserve meaning.
- Note (optional, free text).
- Logged timestamp.

### Workouts and days

- A calendar day holds up to 4 workouts.
- A workout starts when its first set is logged, or when a template is applied.
- Only one workout is live at a time.
  Starting a new workout ends the live one.
- A workout has an explicit End action.
- A workout auto-ends after a configurable period without a logged set (default 4 hours).
  Its end time is backdated to its last set.
- Ended workouts can still be edited and added to.
- A workout holds an ordered list of exercise entries, each holding an ordered list of sets.
- Exercises within a workout can be added, reordered and removed.
  Removing an exercise deletes its sets after a confirmation.
- Deleting a workout is its own action, with a confirmation.

### Templates

- A template is a name, a color and an ordered list of exercises.
- Templates have no targets.
- Template colors come from a curated palette of 12 colors that stay distinct in light and dark mode.
- Gray is reserved for workouts without a template.
- New templates are offered an unused color.
- Applying a template always creates a new workout that copies the template's exercise list and keeps a reference to the template for name and color.
- Editing a template only happens in the template editor and never changes past workouts.
- Deleting a template archives it, so past workouts keep their name and color.
- Removing a template from a workout, from the workout's "More" menu after a confirmation:
  - Clears the workout's template name and color, turning it gray.
  - Keeps exercises that have logged sets.
  - Deletes exercises that have no logged sets.

## Navigation

Four tabs: Today, Calendar, Templates, Settings.

### Templates tab

- Lists active templates by name, each with its color, exercise count and when it was last done.
- "+" opens the template editor for a new template, offered the first color no active template uses.
- Tapping a template opens the editor for it.
  Swipe or the editor's "Delete Template" deletes it after a confirmation.
- The editor has a name, a grid of the 12 colors and the exercise list.
  Colors other templates use carry a small dot, but can still be picked.
  Exercises are added with the same picker as the workout screen, reordered by dragging, and removed by swiping or the delete control.
  A template needs a name to save, and the same exercise appears at most once.
- Nothing changes until Save.
  Cancel with unsaved changes asks before discarding them.

### Calendar

- Monthly calendar, starting on the locale's first weekday.
- Each day cell shows a ring split into equal colored arcs, one per workout, using each workout's template color or gray.
  Arcs go clockwise from the top in the order the workouts started.
- Chevrons or a horizontal swipe move between months.
  A "Today" button returns to the current month.
  Months after the current one are not shown, and future days can't be tapped.
- Below the grid, a summary shows the month's workout count and how many of each template.
- Tapping today switches to the Today tab.
- Tapping any other day opens that day's screen.
  Its workouts open read-only, with Edit to make changes.
- Workouts can be added to an earlier day from there, to fill in a forgotten session:
  - The workout starts at the current time of day on that date and is already ended.
  - It never ends or replaces today's live workout.
  - Its sets are stamped on that date.
  - The 4-workout limit applies to that day.

### Today

- Empty state: two large thumb-zone buttons, "Start template" and "Add movement", plus the mic.
- "Start template" lists templates with the one unused for the longest at the top, so splits rotate naturally.
- With workouts present: the live workout fills the screen, and earlier workouts from today collapse into summary rows at the top.
- Past days opened from the calendar use the same screen with no live workout.
  Their workouts open read-only until Edit is tapped.

### Workout screen

From top to bottom:

1. Exercise list: the workout's exercises top to bottom, scrolling vertically, never sideways.
   Each exercise shows its logged sets beside it on one line, such as "135 × 10 · 185 × 8".
   The selected exercise is highlighted and lists its sets as rows instead.
   Those rows support swipe-to-delete and tap-to-edit, which reopens the pad.
   Tap another exercise to switch, long-press and drag to reorder, "Add movement" at the end.
2. "Last: 225 × 8" hint, which expands to show last session's full set list.
3. Chip row: set type, RPE, note.
4. Pad: the bottom ~40% of the screen.
5. Bottom row: "Log set" (about 3/4 width) and the mic (the rest), mirrored by the handedness setting.

Behavior:

- In a template workout, finishing an exercise moves focus to the next one automatically.
- Adding a movement shows thumb-reachable suggestions first: next in template, recent, often done after the current exercise.
  Voice and search are fallbacks.
- After logging a set, an Undo banner shows for about 5 seconds.
  Undoing the set that started a workout removes the workout, and the screen goes back to its unsaved exercise list.
- Before the first set, the exercise list is a draft that is not saved, so an abandoned draft never leaves an empty workout on the calendar.
- Editing a logged set keeps what was dialed in for the next set and restores it afterwards.
- An ended workout, whether earlier today or on another day, opens read-only: every exercise with all of its sets, and no pad.
  Edit brings up the workout screen, and Done goes back.
  A workout just added to an earlier day opens straight to logging.
- Long-press an exercise in the list to drag it, move it up or down, or remove it.
  Removing an exercise with logged sets asks for confirmation first.

### The pad

- Drag vertically to change weight, horizontally to change reps.
- The axis locks after the first movement.
- Each step is a fixed drag distance, accelerated on fast flicks.
- Haptic ticks on every step, with a stronger tick on milestones: every ten weight steps (every 50 lb with a 5 lb step) and every 5 reps.
- Weight never goes below 0.
  Reps stay between 1 and 100.
- Pre-fill order:
  1. The matching set number from the last session of this exercise.
  2. Today's most recent set, once past last session's set count.
  3. Empty defaults for a never-logged exercise: the bar weight for barbell exercises, otherwise 0, and 8 reps.
- A pre-filled weight keeps its full stored precision until the user moves it, then snaps to the step grid.
- Set type and note carry forward from the previous set of the same exercise.
- RPE starts empty on every set.
- Exact distances and acceleration are tuned on a physical device.

### Chips

- Set type: tap to cycle working, warm-up, drop set, to failure.
- RPE: tap, then drag horizontally to choose.
- Note: tap to type.
  Hold to dictate arrives with natural language in build step 7.
  Dictation uses on-device speech and works without Apple Intelligence.

## Live Activity

While a workout is live, a Live Activity on the Lock Screen and Dynamic Island shows:

- Time since the workout started.
- The last logged set.
- An End button.
- A "Log same again" button that repeats the last set without opening the app.

## Natural language

- Powered by Apple Foundation Models with guided generation, entirely on-device.
- Voice first via on-device `SpeechAnalyzer`, with a typed field as an alternative.
- Supported in v1:
  - Logging one or more sets, for one or more exercises.
  - Fixing or undoing recent sets ("actually that was 6", "delete that last set").
  - Creating templates, on the Templates tab.
- Understands gym shorthand: plates ("two plates" means a 45 lb bar plus two 45 lb plates per side), "same thing", "same again", "5x5", "x5", "at RPE 8", "bodyweight".
- A weight with no unit uses the account unit.
- Exercise names resolve against the catalog and alternative names only.
  The model never invents exercises.
- Unrecognized exercises get a choice in the preview: match an existing exercise, or create a new custom movement.
- Every parse is shown on a preview card before saving.
  The user confirms with one action and can tap any row to fix it with the pad.
- There is no non-AI fallback parser.
  On unsupported devices the mic is disabled and tapping it explains the requirement: Apple Intelligence on iOS 26 or later.

## Settings

- Unit (lb or kg).
- Hand (left or right).
- Bar weight.
- Default weight step per equipment type.
- Haptics on or off.
- Exercise library: browse, add alternative names, create custom movements.
- Apple Intelligence status.
- Auto-end time (default 4 hours).
- iCloud sync status.
- CSV export of all sets.

## First launch

- One screen asking for unit and hand.
- Microphone and speech permissions are requested the first time the mic is pressed, not at launch.

## Build order

1. Project scaffolding, data model, unit conversion, bundled catalog, tab shell.
2. Workout screen with the pad, chips and Log set.
3. Calendar with colored rings.
4. Templates tab with the manual editor.
5. Settings, onboarding, CSV export.
6. Live Activity.
7. Natural language: logging, fixes, template creation, evaluation suite.
