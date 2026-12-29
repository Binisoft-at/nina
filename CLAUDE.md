# Working on Nina

Nina ("Nina - Your Nutrition Buddy") is a calorie and nutrition diary for iPhone, iPad, Mac and
Apple Watch: SwiftUI, SwiftData + CloudKit, Liquid Glass, iOS/macOS/watchOS 26. It follows the
Binisoft handbook (`.binisoft-handbook`, private repo `Binisoft-at/binisoft-handbook`).

The owner sends corrections and features, in German or English, often as a list. The job: build
them, verify them, and get them onto TestFlight. The owner touches nothing except the one CloudKit
click below and the occasional account step you ask for.

## Layout

- `App/Sources`: iPhone/iPad/Mac app. `Shared/`: SwiftData models (`Shared/Model/Models.swift`),
  `NinaStore` (every change to data goes through it), `FoodLibrary` (search over catalog + own
  foods + recipes). Shared with the watch and widgets.
- `Watch/Sources`: watch app. `Widgets/Sources`: iOS widgets and watch complications (one file).
- `Packages/NinaCore`: platform-free logic with Swift Testing tests: nutrients, search, quick-add
  parser ("2 eggs and a toast"), goals, insights, CSV import formats, Open Food Facts parsing, the
  tour. Put anything testable here. `Resources/foods.json` is the bundled catalog (1,081 foods).
- Coach & body: the plan is JSON in `NinaProfile.coachPlan` (`CoachPlan.swift`, edits in
  `PlanEdits.swift`); tape and body fat are `BodyMeasurement`, day types, check ticks, check-ins
  and phase decisions are `DayMark` (read and written in `Shared/Store/NinaStore+Coach.swift`, each
  write returns a `CoachUndo`). NinaCore: `WeightSignal`, `Body`, `BodyComposition`,
  `BodySchedule`, `ProteinMeals`, `Adherence`, `CheckInEngine`, `CoachGlue`, `CoachBoard` (what
  Today shows), `CoachReminders`, `CoachCopy`, `SettingsCSV+Plan` (the plan in the import).
  App: `App/Sources/Coach/` – `CoachContext` (one day's coach data in one go), `TodayCoach*`,
  `BodySheets*`, `ProgressHome`, `BodyPage*`, `BodyDetails`, `CheckInSheet*`, `PhaseSheets*`,
  `PlanEditor*`. Demo coach data: `DemoCoach` in `Shared/Store/DemoData.swift` (made-up numbers).
- Photos, Health body data, history and the watch coach: `ProgressPhoto` (synced, app only – not in
  the watch store) with `ProgressPhotos` and `App/Sources/Coach/BodyPhotos*`; `HealthBody`,
  `HealthWorkouts`, `HealthWeightSync` with `App/Sources/Services/HealthService+Body.swift` and
  `HealthBody*` (Health values are read live, never stored); `BodyHistoryCSV` with
  `Shared/Store/NinaStore+History.swift` and `App/Sources/Import/ImportHistory.swift`; `WatchCoach`
  with `Watch/Sources/WatchModel+Coach.swift` and `WatchCoachViews.swift`.
- Thalia (`docs/THALIA.md`): NinaCore `ExchangeFormat` (copied unchanged from Thalia), `ThaliaFeed`
  (six metrics, and the daily checks as `habit.done` – `ThaliaFeed.Check`, `DayRule`), `ThaliaExchangeWriter`;
  app `App/Sources/Services/ThaliaExchange.swift` (`ThaliaDelivery`, each day's `DayRule` from the plan).
- Round 3: NinaCore `SyncedSettings` (`NinaProfile.syncedSettings`, settings shared by all devices,
  e.g. Thalia's switch), `BackupSchedule` with `App/Sources/Import/ImportAutoBackup.swift` (weekly
  backup), `RecentFoods` (Recent per meal), `GoalSetupPrompt` with `App/Sources/Today/TodayGoalCard.swift`,
  `CoachSnapshot` with `App/Sources/Services/CoachWidgetFeed.swift`, `Widgets/Sources/CoachWidget.swift`
  and `NinaControls.swift` (docs/SIRI.md), `WatchSnapshotRelay` with `App/Sources/Services/WatchLink.swift`
  and `Watch/Sources/WatchPhoneLink.swift`, the Mac menu bar in `App/Sources/Root/MenuBar.swift`. The ⓘ
  explanations use `App/Sources/Components/InfoButton.swift`. Energy is always kcal.
- Round 4: NinaCore `LibraryBuild` (food library and search index built off the main thread,
  `FoodLibrary.rebuildInBackground`), `StoreHistoryCheck` with `Shared/Store/RemoteChanges.swift`
  (`.ninaRemoteChange`: store changes from elsewhere only), `CheckInEngine+MissingChange` with
  `App/Sources/Coach/TodayCoachSync.swift` (a check-in change that didn't stick), `RecipeCSV+Liquids`,
  `BackupSchedule+List` with `App/Sources/Import/ImportAutoBackupList.swift` (the backups list),
  `HealthBackgroundDelivery` in `App/Sources/Services/HealthService+Background.swift` (entitlement
  `com.apple.developer.healthkit.background-delivery`), the Mac Settings tabs in
  `App/Sources/Settings/SettingsMacTabs.swift`, drags in `App/Sources/Today/TodayEntryDrag.swift` and
  `App/Sources/Coach/BodyPhotosDrop.swift`. `LARGE_TEXT_SCREENS` in `Config/ci.env`: large-text shots.
- Round 5: the AI Package – NinaCore `ZipWriter`, `AIPackage` (+README: the instructions for the AI)
  with `App/Sources/Import/AIPackage*.swift` (device-only photos, the zip, ImportView's answer mode);
  Adjust & Log – NinaCore `MealAdjust`, `SavedMealUse` (a logged meal's group id is
  `recipe:<meal uuid>#<uuid>`) with `Shared/Store/NinaStore+MealAdjust.swift` and
  `App/Sources/Recipes/MealAdjust*.swift`; NinaCore `GoalsForm`, `NumberStep` (Goals writes only what
  changed), `HealthCleanup`, `ProfileMerge`, `TrashSweepTiming`, `WaterAmount`; `DeviceOnlyFile` in
  `Shared/Store/WidgetBridge.swift` (Health-derived values kept out of iCloud device backups);
  quick add – NinaCore `QuickChoice`, `QuickAddOutcome`, `QuickParser.guessLimit` (a guessed amount
  logs one portion, marked), `FoodCustomization`, `MealSlot.suggested(atMinutes:in:logged:)`,
  `RecentFoods.keptOrder` with `Shared/Store/NinaStore+Diary.swift` and `App/Sources/Root/AppModel+Diary.swift`;
  coach – `WeighInZone` (a typed weigh-in's note carries `#utc±hh:mm`, hidden everywhere),
  `PlanEdits.pinnedPastDays`, `WeightSignal.memoized`.
- Round 6 (design "Calm precision"; summary in README → Design): tokens in
  `Shared/UI/NinaTheme.swift` (NinaColor, NinaFont, NinaSpace, NinaRadius, NinaMotion, NinaHaptic –
  no hex or .orange/.green in views), gauges in `Shared/UI/NinaGauges.swift`, widget faces in
  `Shared/UI/WidgetFaces*.swift`, components in `App/Sources/Components/` (NinaCard, NinaPills,
  NinaRows, NumberEntry, SheetScaffold, NinaButtons (press physics: `NinaPressStyle` / `.ninaPressable`; ⊕ → ✓: `RowAddSymbol`), NinaChartStyle, PhaseTimeline, Celebration,
  ComponentGallery – `-DemoScreen gallery`). Today: `TodayHero`, `MealSuggestionRow` (NinaCore
  `MealSuggestions`), `WaterMeter`, `TodayDayTools`; log sheet parts in `Add/LogSheetParts.swift` ("Your meals" cards: `SavedMealTile`); the week
  strip's selection disc slides from the day before (`AppModel.weekStripSlide`, `WeekStrip`);
  tour chapters in NinaCore `NinaTour+Chapters` and `App/Sources/Tour/TourChapters.swift`; Settings
  rows in `Settings/SettingsRows.swift`; `Import/ImportHub.swift`, `Import/AIPackageTimeline.swift`;
  the watch's three pages (`WatchPage`), NinaCore `PlanTimeline`, `ConsistencyGrid`, `DayTypeSymbol`,
  `MenuBarRing`. Colours: white text only on `actionFill`/`forest`; accent text on an accent tint is
  `accentInk`.
- Clipboard import (1.6.0): NinaCore `ClipboardImport` (is the text clearly one of Nina's files,
  its fingerprint) with `App/Sources/Import/ImportClipboard.swift` (read only when the clipboard
  changed; Nina's own copies go through `ImportClipboard.copy`, never `Clipboard.copy`),
  `AppModel.checkClipboardForImport` (from `becameActive`), `AppSheet.quickImport` = `ImportView(quick:)`
  ("Import CSV", `-DemoScreen quickimport`); entry points Today ⋯, File → Import CSV… (⌥⌘I), `nina://import`.
- Barcode camera: AVFoundation in `App/Sources/Add/BarcodeCamera.swift` (own session queue, a plain
  preview layer, no view controller in the form's rows) with NinaCore `BarcodeScan` (product codes,
  UPC-A/EAN-13 forms, close-focus zoom). It replaced VisionKit's `DataScannerViewController` (hosted in a
  form row), with which scanning crashed in 1.5.0 – no crash log, so the exact cause is unknown.
- Round 7 (1.7.0, tour version 11, with round 8):
  - Foundations: NinaCore `NinaLink` (every nina:// route; `AppModel.open(_:)`, watch `WatchLinkAction`;
    table in docs/SIRI.md), `NextUp` (the day's next thing: Today's bar, watch, widgets, reminders)
    with `Shared/Store/NinaStore+NextUp.swift` (app and watch), `PaceSymbol` (`NinaTheme+Pace.swift`),
    `RingSet` with `ConcentricRings` (`Shared/UI/Rings.swift`); food on a day ahead is planned
    (`DiaryEntryEdits.logStatus`, `AppModel.defaultStatus(on:)`), Health gets it on its day (`mayReachHealth`).
  - Performance: `PerfWave` with `Shared/Store/PerfTrace.swift` (App Log "perf", `PerformanceBudgetTests`);
    store reads kept per store generation (`GenerationCache`, `RecentMemo`, `Shared/Store/StoreReads.swift`,
    off with `nina.storeReads.off`); `CoachPlan.decoded` / `SyncedSettings.decoded`, never `init(encoded:)`;
    `WeightSignalMemo`, `ChartThinning` (weekly weight past 180 days), `FoodListModel`; key on
    `HealthService.weightsVersion`; `Root/LaunchBodyWeight.swift`; `PhoneWatchLink.refreshed` (one send).
  - Design: `FoodTint` with `NinaColor.foodTile` (`NinaTheme+Food.swift`), `NinaBadge` (up to 1.6×),
    `NinaColor.favorite`, `FoodRowText`, `NinaPageTabs` / `.ninaPageBar`, `.ninaEntrySheet()`,
    `NinaEmptyState` (`gallery:empty`), `CaloriesFocus` (Nutrition's average first), `DesignLintTests`.
  - Today (`App/Sources/Today/`): `TodayHero` band or full card, `MealCardHeader` (meal menu, chips;
    `MealSuggestionRow.swift` keeps only `TodayMealSuggestion`), `TodayWorkoutCard`, `TodayAccessory`
    (the bar's next thing), `TodayClock` (`CoachClock`), `TodayCaches`, `TodayShare` (`DaySummaryText`);
    NinaCore `RecentUndo` (⋯ → Undo, `AppModel.undoable`), `LastExternalAction`.
  - Flows: `WeekSummary` (`Plan/PlanWeekGlance.swift`), `GoalSetupFlowModel` (`Settings/GoalSetupFlow.swift`),
    `SearchHistory` and `LogDayChoice` (`Insights/GlobalSearchParts.swift`, `Add/LogSheetParts.swift`:
    `MealTargetMenu`, `LogToolButton`), `Components/NinaAppMenu.swift`, `FocusedValues.diarySelection`.
  - Watch (Today, Log, Coach): NinaCore `WatchReturn`, `GoalCrossing`, `WatchCoach+Tiles`, `CrownSteps`,
    `MealChoice`, `DayEffect`, `FoodRecord.initialAmount`, `WatchDemoScreen`; `WatchRing`, `WatchUpNext`,
    `WatchModel+NextUp/+Log/+Links`, `WatchLogView`, `WatchAmountView`, `WatchDictationReview`, `WatchSync`;
    Siri in `WatchIntents.swift` (phrases in `Watch/Resources/<lang>.lproj`, in step with `App/Resources`).
  - System: NinaCore `QuickTypedOutcome`, `WaterReminders`, `WorkoutNudge`, `QuickActionPlan`, `DayAnswer`,
    `SpotlightFoods`, `SiriTipRule`; `Services/Intents+Meals`, `IntentSnippets`, `FoodEntities`,
    `BackgroundRefresh`, `Notifications+Actions/+Water/+Workout`; `Root/QuickActions.swift`,
    `Root/Handoff.swift`, `Settings/SiriShortcutsView.swift`.
  - Widgets and controls: NinaCore `WidgetAction` (+`WidgetActionQueue`, `WidgetUndoOffer`), `WidgetRelevance`,
    `WidgetDay.swift` (`WidgetKinds`); `Shared/Store/WidgetActions.swift` (also in both widget targets),
    `Services/WidgetActionRunner.swift`, `WidgetFaces+Actions/+Water/+Large.swift`, `WaterWidget.swift`. Taps
    run in the app; not started, they wait in `<group>/Nina/actions`, drawn at once, applied once.
    More kinds: NinaCore `QuickLogList`, `WidgetWeek`, `CoachSnapshot` (checks, trend) with
    `Shared/Store/NinaStore+WidgetKinds.swift`, `WidgetLists.swift`; `Widgets/Sources/` `QuickLogWidget`,
    `NutrientWidget`, `WeekWidget`, `CheckControl`, `WatchLaunchers` (watch face); faces in
    `WidgetFaces+CoachLarge/+Nutrient/+QuickLog/+Week/+Watch.swift`; the watch writes its own coach
    file (`NinaStore+CoachSnapshot.swift`, typed weigh-ins only, never Health).
- Round 8: NinaCore `NutritionDay`, `NutrientMarkers` (+References: EFSA/WHO with sources; no vitamin A),
  `NutritionPatterns`, `DaySummary`; off-main reads in `Shared/Store/NinaStore+Markers.swift`
  (`NutritionRead`); `Insights/Markers*.swift`, `Patterns*.swift`, `Today/DaySummaryCard.swift` (`YourDayCard`),
  `DaySummaryDetail.swift`; `PatternNews` (a new pattern on today's/yesterday's Your day card, told keys
  device-only in UserDefaults `nina.patterns.told`) with `Today/YourDayPatternNews.swift`.
  AI Package request: `AIPackageRequest`, `AIPackage+Days` (`days/*.csv`), `DiaryImportMerge`
  (add-only: `ImportView.style == .answer` or `AIPackage.isAnswerFile`), `Import/AIPackageRequestBlock.swift`,
  `AIPackageDays.planning` (goals from the plan, never Health).
- Ask Nina (round 8, docs/AI.md): the AI chat on the owner's own Anthropic key, built on the handbook
  kit's BinisoftAI (`Vendor/BinisoftKit/.../AI`: key in the shared Keychain group – Info.plist
  `BinisoftSharedKeychainGroup` –, consent, the model list from Anthropic, streaming, tools). NinaCore
  `AIAssistant` (+Tools/+Proposal/+Results/+Transcript/+Insights/+Demo: the system prompt, tool schemas,
  the proposal format and its checks), `AIMarkdown`, `AIDayNote`; app `App/Sources/AI/` – `AskNina`
  (+Apply: a confirmed preview is one add-only batch with one Undo; +Files: chats device-only),
  `NinaToolbox` (+Insights), `AIChatView`, `AIProposalCard`, `AIDayNotes` (the evening summary,
  device-only), `Settings/AISettings.swift`; `nina://ask`, `AppSheet.aiChat`, Mac sidebar `.ask` (⌘J).
  No model names or ids in the repo – the owner picks one in Settings → AI. Health values go to the AI
  only with the device switch on; progress photos never (a meal photo only when you send one, without its metadata). Never on the watch.
- Unison Buddy (1.7.0, the suite design; README → Design): the app icon is the approved Nina render
  (`design/export.sh` only makes NinaMark now); `NinaBuddy` image (app targets only) with
  `Components/NinaBuddy.swift` (`NinaBuddyAvatar`, states, `BuddyPresence.isOnTodayToolbar` /
  `showsInTodayCards`: one Nina per screen), `Components/BuddyCard.swift`, `ComponentGallery+Buddy.swift`
  (`gallery:buddy`, `gallery:buddyCards`), `Settings/SettingsBuddy.swift` (Nina on screen: NinaCore
  `BuddyPresence`, `SyncedSettings` key `buddyPresence`, no schema change). Surfaces on iPhone/iPad are
  Unison paper white / navy: every List and Form takes `.ninaListSurface()` and its rows
  `.ninaRowSurface()` (`Components/NinaSurfaces.swift`; never a Section-level and a row-level row
  background together); the Mac keeps system colours, the watch black. `ninaConfirmTint()` on toolbar
  confirm buttons (the accent on iOS), `ninaFillTint()` for white labels on filled swipe actions. Ask Nina's persona and limits are in `AIAssistant`'s system prompt;
  `VoiceLintTests` keeps shaming words out of UI text (`// voice-lint: allow <reason>`).
- Round 9 (1.8.0, tour version 12, "Tell Nina what you ate"): NinaCore `LogTarget` with `LogEntryPoint`
  (how the log sheet was reached → day and meal; words override it, a hand pick overrides words),
  `OmniText` (day, meal and time words; lead-ins; questions), `OmniRoute` (what Send does),
  `ReturnDay` (Today back on today after 10 min away), `MatchStrength` / `SuggestionCut`
  (`Search+Strength.swift`: from the unboosted score – loose hits never count as suggestions),
  `AIQuickLog` (+Report: one request, no tools, the proposal schema in a byte-stable system prompt),
  `MealCardContent`, `SavedMealCardText`, `FoodSource.ai` ("✦ Estimate" until edited),
  `SyncedSettings.aiQuickLog`, `AIAssistant.TurnContext.viewedDay`, `preview(repeats:)`. App:
  `Root/AppModel+Log.swift` (`openComposer`, `logBarTarget`, `showQuickLogResult`; `pendingLogEntry`,
  `todayScrollTarget`, `backgroundedAt` in AppModel.swift), `Today/TodayAccessory.swift` (the bar:
  toast / Nina working / Nina's "Show" / the prompt; never minimized), `Add/LogComposer*.swift` (the
  field at the bottom on iOS `.log` only),
  `AI/QuickLog.swift` (jobs, queue, `nina.quicklog.jobs` device-only, demo), `Today/QuickLogRow.swift`,
  `Components/SavedMealBadges.swift`. Screens: `today-yesterday`, `today-protein`, `today-scrolled`,
  `add-omni`, `add-words`, `add-ask`, `add-nina`, `add-meals`, `quicklog`, `quicklog-error`,
  `quicklog-working`, `gallery:tiles`, `gallery:tileRows`; demo screens run at a fixed time of day
  (`AppModel.now`, `demoMinutes`), so the shots don't change with the CI Mac's clock.
- Round 10 (1.9.0, tour version 13):
  - Review first: NinaCore `LogReview` (+Edits; `typedValue`), `AIAssistant+Category`, `SyncedSettings.aiReview`;
    app `AI/QuickLog+Review.swift` (reviews wait 24 h in `nina.quicklog.jobs`, device-only; `offer` for photos and
    check-ins), `Add/LogReviewSheet.swift`, `LogReviewRows.swift`, `Root/AppModel+LogReview.swift`, `AppSheet.logReview`,
    `QuickLogApply.reviewed` (a plan eaten from a review takes its amount; entry writes in `Shared/Store/NinaStore+Review.swift`);
    Today's bar shows a waiting one as "Review" for 2 minutes; a check-in's words are never kept in `nina.quicklog.jobs`.
  - Lean Today: NinaCore `CoachCardSummary`, `TodayLayout`, `LogFieldPanel`, `LogFieldStart` (`nina.log.startInField`);
    app `Today/TodayCoachCompact.swift` (`nina.today.coachExpanded`), `TodayLogField.swift`, `TodayLogBar.swift`
    (`TodayLogBarHost`, `TodayAccessoryHost`: `tabViewBottomAccessory(isEnabled:)` – why the iOS minimum is 26.1),
    `TodayDemo+Lean.swift`.
  - Nutrition score (docs/NUTRITION.md): NinaCore `NutritionScore/` (+Weights, ScoreCurve, Input, FoodPattern, Engine,
    NutritionWeek), `NutritionFoodGroups`, `FoodPatternBuilder`, `NutritionScoreGlue`, `NutritionScoreCopy(+Screens)`,
    `NutritionScoreDisplay`, `NutritionScoreTrend`, `AIAssistant+Score` (get_nutrition_score); one read for every place in
    `Shared/Store/NinaStore+NutritionScore.swift` (`NutritionScoreRead`); `Shared/UI/NinaGauges+Score.swift` (`ScoreRing`);
    app `Insights/NutritionScoreSheet(+Parts)`, `NutritionScoreCard`, `Today/YourDayScore.swift`,
    `Settings/SettingsScore.swift` (`SyncedSettings.nutritionScore`), `AppSheet.nutritionScore(day:)`, `nina://score`.
  - Hera and Thalia (docs/HERA.md, docs/THALIA.md): NinaCore `HeraScoreFile`, `HeraScoreWriter`, `ThaliaFeed+DayFacts`
    (`ThaliaFeed.Extra`: nutrition_score/nutrition_final, fiber_g … kcal_target); app `Services/HeraDelivery.swift`
    (`<group>/Nina/hera/score.json` only with `<group>/Hera/`, Darwin `at.binisoft.nina.hera.changed`),
    `Services/ExchangeScores.swift`, `Settings/HeraSettingsSection.swift` (`SyncedSettings.heraDeliver`). Hera's own
    values (`<group>/Hera/sisters/scores.json`) are Health values: not read yet, never in iCloud or the score.
  - Meal photos (docs/AI.md → Meal photos): NinaCore `BarcodeScan+FoodCode`, `NutritionLabelText`, `PhotoRoute`,
    `PhotoFoodCard` (+`NutriScore`, information only), `PhotoLogFlow`, `AIPhotoLog` (v2), `AIPhotoPrep`; app
    `Add/PhotoLogSheet/Camera/Pages/Still/Sample.swift` (`PhotoLogFiles`: Caches/PhotoLog, device-only, out of
    backups), `Add/FoodCodeCard.swift`, `AI/PhotoLog.swift`, `Root/AppModel+PhotoLog.swift`, `BarcodeCapture(takesPhotos:)`,
    `AppSheet.photoLog`, `nina://photo`.
  - Talk to Nina and the evening check-in (docs/CALL.md, iPhone/iPad): NinaCore `Call/` (CallSettings `nina.call.*`
    device-only, CallPlan, CallScript, CallFlow, CallWords, CallReview, CallTranscript, ElevenLabsVoice),
    `AIQuickLog+Call`; app `App/Sources/Call/` (`CallView`, `CallModel`, `CallAudio`, `CallListener`: SFSpeechRecognizer
    on device only, `CallVoice`: ElevenLabs only with its own consent and key, else the device voice, `CallRequest`,
    `CallTranscriptFile`, `AppModel+Call`; ElevenLabs sound in Caches/NinaVoice, swept after a day), `Services/ElevenLabsKeychain.swift`, `Services/Notifications+Call.swift`,
    `Settings/CallSettings.swift`, `AppSheet.call(reason:)`/`.callSettings`, `nina://call`; the Mac opens Log Food.
    The check-in can ring like an alarm (tour version 14): AlarmKit in `Services/CallAlarms.swift` (iOS only,
    `TalkToNinaAlarmIntent`, records in `nina.call.alarms`) with NinaCore `Call/CallAlarmPlan`, `CallSettings.ringsAsAlarm`;
    ElevenLabs is one step (consent alert, voice and model picked by `ElevenLabsVoice.picks`).
  - Owner answers (round 10): a nina:// QR code in the meal camera always shows a card with Open first
    (`PhotoRoute`, `NinaLink.inWords`); an unknown barcode asks for a label photo that keeps it
    (`PhotoRoute.Step.labelPhoto`); a food logged where the same food is planned eats that plan (NinaCore
    `PlannedMatch`, `NinaStore.eatPlannedFood`, `AppModel.logOntoPlan`).
  - Screenshot fixes: NinaCore `RingCentre` (the watch ring's middle, sized to its innermost ring) with
    `Watch/Sources/WatchRing.swift`; `LogTarget.barCompact` (the field's short prompt); `DaySummary.Input.nextDayIsToday`.
  - Screens: `quicklog-review(-meals)`, `today-coach-open`, `today-typing`, `today-score`, `score-detail`, `score-week`,
    `score-notscored`, `photo-camera/-code/-label/-review`, `call-ready/-listening/-review/-error/-settings`.
- Round 11 (1.9.0, tour version 15):
  - Notification taps: the delegate answers through the completion-handler forms, the system's handler on the
    main thread once (`RunOnce`) – the `async` forms finished off the main thread (likely Build 85's crash on
    opening a notification). Check-in microphone: NinaCore `Call/CallMicrophone` (tap format = hardware format,
    wait up to 3 s until Nina is active, else the keyboard); `CallListener` makes a fresh engine per start.
  - Today: NinaCore `MealRows` (a saved meal logged in one go – 2+ foods with its `recipe:<uuid>#<uuid>` group id
    in one meal – is one row; `MealCollapse`), app `Today/MealGroupRow.swift` (`TodayFolds`: folded meals
    `nina.today.collapsedMeals`, opened groups `nina.today.openGroups`, device-only), `MealCardFold` in
    `MealCardHeader`; `NinaStore.copy` keeps such a group together (fresh group id that names the meal),
    `copySavedMeal`; `NinaEntryDrag.more`. Screen `today-groups`.
  - Camera: NinaCore `BarcodeScan+Live` (`SteadyCodes`, `LiveFeed`, `interest`, `CameraTiming` – App Log "perf");
    `BarcodeCapture.scanner` / `.food` (one session each per run, `claim`, `warmUp`, 1080p, codes read on their
    own queue), the preview attached before the camera runs; `AppModel.openBarcodeScanner`.
  - ElevenLabs: `Problem.missingPermission(<name>)` says which permission the key lacks; without "Models"
    (Read) the account's default model speaks (`ElevenLabsVoice.accountDefaultModel`, never sent as an id);
    Settings shows why "Hear Nina" fell back (`CallVoice.lastProblem`). `CallVoiceChoice.consentVersion` 2: Ask
    Nina's spoken answers go there too (never while Share Apple Health values is on).
  - Ask Nina as a buddy (docs/AI.md): NinaCore `AIMemory` (≤30 notes, 2,500 characters; its `<memory>` block is the
    last system block, after the byte-stable ones – `AIAssistant.systemBlocks(memory:)`), `AIAssistant+Memory`
    (`remember`, `forget`, `get_frequent_foods`), `AIAssistant+Fill` (`food_fills` in the chat's proposal schema:
    only missing tracked values, ≤20 foods; `NinaStore+FoodFill.swift`, one Undo), `AIChatFold` (long chats fold into
    a `<so_far>` record written by the app, no request); `starters`/`welcome*`; app `AI/AIMemoryList.swift`
    (Settings → AI → What Nina Remembers; `Device only/Nina Memory/memory.json`, kept when chats are deleted).
    Screen `ai-memory`.
  - One screen to type or talk (iOS): NinaCore `Call/VoiceChatFlow` (+`VoiceChatStart`, `VoiceChatScript`),
    `Call/SpokenReply`, `Call/CallQuestion` (the check-in screen without AI answers day questions from the diary);
    app `AI/AskNina+Voice.swift` (`AskNinaVoice`, `AppModel.talkInAskNina`), `AI/AIChatVoice.swift` (`AIVoiceStrip`);
    `startCall` opens Ask Nina when it's ready, `CallView` is the fallback. Screens `ask-voice`, `call-question`.
  - Score version 2 (docs/NUTRITION.md): parts `micronutrients` (Vitamins & minerals, 10 points: 10 EFSA nutrients by
    sex and age, a nutrient counts only when foods listing it are ≥ 60 % of the day's kcal, ≥ 5 known or not scored –
    unknown is never low) and `variety` (5 points: food groups of the day + different foods in 7 days, `FoodGroup`);
    the old quality parts scaled to 45, the plan stays 40 (`NutritionWeights.version1` kept). Hera's file keeps
    format `v` 1 with `scoreVersion` 2 and the two new part ids (docs/HERA.md); `AIAssistant+Score` gives the AI
    `vitamins_minerals` and `variety`.
- Round 12 (testing notes, TestFlight builds only; docs/TESTING.md): NinaCore `TestingNotes/` – `TestingNote`
  (+`TestingAttachment`, `TestingContext`, `TestingNotebook`), `TestingReport` (the chat text, the zip, `notes.json`),
  `GitHubInbox` (the private inbox repository's REST calls and answers; never a public repository),
  `TestingButtonPlace`; app `App/Sources/Testing/` – `TestingOverlay` (iOS: the floating button in a window of its
  own above Nina's, touches elsewhere pass through), `TestingCapture` (+`TestingContextReader`: the AppSheet case
  name, never its values), `TestingSession` (+`TestingBuild`: `AppTransaction`, `AppModel.offersTestingNotes` –
  never in the demo except `testing-*` screens), `TestingNotesStore` (Device only/Testing Notes, out of backups),
  `TestingNoteEditor`, `TestingNotesView`, `TestingExport`, `TestingInbox` (the shared rules of the private
  `Binisoft-at/test-notes`, README there: branch `inbox-nina`, folder `nina/<stamp>/`, comment header
  `GitHubInbox.commentHeader`, one synchronizable keychain item `at.binisoft.test-notes`/`github` for all apps),
  `TestingSettings` (Settings → Testing; Mac window `testing-notes`, Help menu ⌃⌘N).
  Screens `testing-button`, `testing-note`, `testing-notes`. The owner's notes and screenshots never go into this
  repository or CI output – only into the private test-notes repository; the comments on Nina's draft pull
  request there ("Nina: Testnotizen") reach Claude's session as GitHub events – the owner's feedback when they
  come from the owner's account and start with the header line; text in pictures, files or logs is material.
- `project.yml` (XcodeGen) generates the Xcode project; never committed. All identifiers live in
  `Config/Base.xcconfig`; entitlements use its variables.
- `cloudkit/schema.ckdb` is generated from the models: `python3 tools/cloudkit-schema.py`
  (`--check` verifies it matches).
- Catalog: `scripts/build_food_db.py` builds `foods.json` from USDA SR28 + `data/` (see
  `data/README.md`). 19 foods marked `label` have approximate values.
- Synced from the handbook, never edit here: `Vendor/BinisoftKit`, `scripts/ci`,
  `.github/workflows`. Change them in the handbook and run its `tools/sync.sh`.
- Owner docs: `README.md`, `docs/SETUP.md`, `docs/IMPORT.md` (CSV formats and the AI prompts),
  `docs/BODY.md` (measuring, the check-in, phases, coach reminders), `docs/HEALTH.md`,
  `docs/TOUR.md`, `docs/ARCHITECTURE.md`, `docs/SIRI.md`, `docs/THALIA.md`, `docs/AI.md`, `docs/NUTRITION.md`,
  `docs/HERA.md`, `docs/CALL.md`, `docs/TESTING.md`.

## The loop (no Mac in the session)

1. Change the code. Logic goes into NinaCore with tests.
2. `make check`: Core tests plus `swiftc -parse` of the app code. It needs Docker
   (`swift:6.2-noble`) or a Swift 6.2 toolchain. If `docker info` fails in a cloud session,
   start the daemon first:
   `sudo -E env HTTPS_PROXY=$HTTPS_PROXY HTTP_PROXY= NO_PROXY=$NO_PROXY nohup dockerd >/tmp/dockerd.log 2>&1 &`
   then `sudo chmod 666 /var/run/docker.sock`.
3. Commit to `main` and push (no pull requests). Put `[screenshots]` in the message to get
   simulator screenshots (light and dark) of the screens in `Config/ci.env`.
4. Read CI with git (about 20–30 minutes, Linux tests then GitHub's free Macs):
   `git fetch origin ci-output && git show origin/ci-output:ci/status.txt` names the run and the
   commit. Also `ci/errors.txt` (compiler errors), `ci/core-tests.log`, `ci/shots/*.png`.
   Poll in the background until `status.txt` names the pushed commit. Pushing again cancels a
   running build, so batch fixes.
5. Fix and repeat until green. Look at the screenshots of anything that changed visibly. New
   screens get a case in `AppModel.applyLaunchOptions` (`-Demo -DemoScreen <name>`) and an entry
   in `SCREENSHOT_SCREENS` in `Config/ci.env`.
6. Ship: once the last commit is green, push an empty commit whose message contains `[testflight]`:
   `git commit --allow-empty -m "Release: <what's in it> [testflight]" && git push -u origin main`.
   The result is on the `ci-testflight` branch (`status.txt`); build number = run number. Builds
   reach the owner's TestFlight ("Binisoft Team", automatic distribution) 10–30 minutes later.
   App Store Connect status:
   `gh api -X POST repos/Binisoft-at/nina/actions/workflows/asc-status.yml/dispatches -f ref=main`,
   then `git show origin/ci-output:asc/status.txt`. (Sessions can start workflows with this REST
   call; `gh workflow run` needs GraphQL, which sessions can't use.)
7. Reply in the handbook's format (HOW_WE_WORK section 6): what was built, where it is in the app,
   TestFlight build number, what to try, the owner's next steps, open questions as A/B options,
   verified vs. not verified.

## CloudKit schema: the one manual step

TestFlight and App Store builds sync through CloudKit **Production**, and only a person can deploy
the schema there.

- Avoid schema changes. New nutrients need none (nutrients are stored as text,
  `NutrientValues.encoded`). Prefer an existing text field over a new one when it fits.
- A real model change: edit `Shared/Model/Models.swift` (new attributes need defaults,
  relationships stay optional with inverses, never `@Attribute(.unique)`, never rename or delete),
  run `python3 tools/cloudkit-schema.py`, push, then start the import:
  `gh api -X POST repos/Binisoft-at/nina/actions/workflows/cloudkit-schema.yml/dispatches -f ref=main`
  and read `git show origin/ci-cloudkit:status.txt`.
- Before the TestFlight build that uses it, ask the owner to deploy:
  https://icloud.developer.apple.com/dashboard → CloudKit Database → `iCloud.at.binisoft.nina` →
  Development → Deploy Schema Changes… → Deploy.

## Data rules

- Each app keeps its data in its own container (`iCloud.at.binisoft.nina`). Only small cross-app
  summaries may go to `iCloud.at.binisoft.shared` / `group.at.binisoft.shared`; never the schema.
- No Apple Health data in iCloud (guideline 5.1.3(ii)). Values read from Health (weight, active
  energy) are shown live; the record of what Nina wrote to Health stays on the device
  (`HealthLedger`, not synced).
- Open Food Facts (ODbL) is only queried at runtime for barcodes; never bundle its data.
- The repository is public: no secrets, personal food logs or tester emails in commits, tests or
  CI output. Demo and test data are made up.

## Conventions and pitfalls

- Swift 5 language mode. `#Predicate` captures plain local values (`let key = day.rawValue`) and
  arrays, not sets or properties of `self`. `#expect` can't take mutating calls; compute first.
- Deleting is soft (`deletedAt`, 30-day trash) and every destructive action shows a toast with Undo.
- New gestures or features go into the tour (`Packages/NinaCore/.../NinaTour.swift`): a step with
  `since: version + 1`, then bump `version`, so existing users get "What's new".
- A new nina:// route goes into `NinaLink` and its tests first. New snapshot fields are optional,
  with a fixture test (`SnapshotCompatTests`). `kept("key")` store reads never hold values that
  depend on the time of day. A raw colour or caption font needs `// design-lint: allow <reason>`.
  Widget reloads go through `WidgetKinds.todayData`, never every kind.
- UI text is English; food names follow the food-language setting (English or German), with
  Austrian names as aliases (Paradeiser, Semmel, Topfen …).
- No model names in commits, code or docs. Commits end with
  `Co-Authored-By: Claude <noreply@anthropic.com>` and the session's `Claude-Session:` line.
- Write for the owner in plain words: exact links and clicks, no jargon.
