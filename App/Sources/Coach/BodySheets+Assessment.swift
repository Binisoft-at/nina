import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// A body-fat assessment (`AssessmentSheet`, `AppSheet.assessment`); a record edits it. Body fat %
/// with how it was measured (each method, and each device, is its own series), the device for a
/// scale or BIA, optional lean and fat mass from the device, conditions, time and a note. Fat and
/// lean mass show live from the body weight around that day (the 7-day average for today).
/// Owns its NavigationStack and `.sheetFrame`.
struct AssessmentSheet: View {
    let record: BodyMeasurement?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var method: BodyMethod
    @State private var device: String
    @State private var bodyFat: String
    @State private var leanKg: String
    @State private var fatKg: String
    @State private var boneKg: String
    @State private var time: Date
    @State private var conditions: [BodyCondition]
    @State private var conditionsEdited: Bool
    @State private var note: String
    @State private var context: BodySheetAssessmentContext?
    @State private var confirmsDiscard = false
    @State private var isSaved = false
    /// What the sheet opened with, for "Discard changes?".
    private let initialTyped: [String]
    private let initialMethod: BodyMethod
    private let initialTime: Date

    init(record: BodyMeasurement?) {
        self.record = record
        let values = record?.bodyValues ?? BodyValues()
        let method: BodyMethod = record.map { $0.bodyMethod ?? .estimate } ?? .scale
        let shownMethod = BodySheetAssessment.methods.contains(method) ? method : .estimate
        let typed = [values.bodyFat, values.leanKg, values.fatKg, values.boneKg].map { $0.map { BodySheetNumber.text($0) } ?? "" }
        let start = record?.time ?? Date()
        _method = State(initialValue: shownMethod)
        _device = State(initialValue: record?.device ?? "")
        _bodyFat = State(initialValue: typed[0])
        _leanKg = State(initialValue: typed[1])
        _fatKg = State(initialValue: typed[2])
        _boneKg = State(initialValue: typed[3])
        _time = State(initialValue: start)
        _conditions = State(initialValue: record.map { BodySheetConditions.parse($0.conditions) } ?? [.morning, .fasted])
        _conditionsEdited = State(initialValue: record != nil)
        _note = State(initialValue: record?.note ?? "")
        initialTyped = typed + [record?.note ?? ""]
        initialMethod = shownMethod
        initialTime = start
    }

    /// Something typed or changed that Cancel or a swipe down would lose. (A new sheet's
    /// automatic method, device and conditions don't count.)
    private var isDirty: Bool {
        if [bodyFat, leanKg, fatKg, boneKg, note] != initialTyped { return true }
        guard let record else { return false }
        return method != initialMethod || deviceName != (BodySheetAssessment.usesDevice(initialMethod) ? record.device : "")
            || time != initialTime || conditions != BodySheetConditions.parse(record.conditions)
    }

    // MARK: Derived

    private var bodyFatValue: Double? {
        guard let value = BodySheetNumber.parse(bodyFat), BodySheetAssessment.bodyFatRange.contains(value) else { return nil }
        return value
    }

    private var bodyFatIsInvalid: Bool {
        if BodySheetNumber.isInvalid(bodyFat) { return true }
        guard let value = BodySheetNumber.parse(bodyFat) else { return false }
        return !BodySheetAssessment.bodyFatRange.contains(value)
    }

    /// Lean, fat or bone mass typed but not a number, or not a sensible kg value.
    private var massIsInvalid: Bool {
        [leanKg, fatKg, boneKg].contains { (text: String) -> Bool in
            if BodySheetNumber.isInvalid(text) { return true }
            guard let value = BodySheetNumber.parse(text) else { return false }
            return value >= 300
        }
    }

    private var canSave: Bool { bodyFatValue != nil && !massIsInvalid }

    private var deviceName: String {
        BodySheetAssessment.usesDevice(method) ? device.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }

    private var point: BodyCompositionPoint? {
        guard let context, let fat = bodyFatValue else { return nil }
        return context.point(bodyFat: fat, method: method, device: deviceName, leanKg: BodySheetNumber.parse(leanKg),
                             fatKg: BodySheetNumber.parse(fatKg), boneKg: BodySheetNumber.parse(boneKg), time: time)
    }

    private var showsDeviceValues: Bool {
        method != .estimate || !leanKg.isEmpty || !fatKg.isEmpty || !boneKg.isEmpty
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            Form {
                valueSection
                methodSection
                compositionSection
                if showsDeviceValues { deviceValuesSection }
                BodySheetConditionsSection(conditions: $conditions, sex: app.settings.body.sex) { conditionsEdited = true }
                detailsSection
                if record != nil { deleteSection }
            }
            .formStyle(.grouped)
            .ninaListSurface()
            .navigationTitle("Body Fat")
            .inlineNavigationTitle()
            .toolbar { toolbar }
            .onAppear(perform: load)
            .onChange(of: time) { _, _ in setAutomaticConditions() }
            .onChange(of: method) { _, _ in methodChanged() }
            .confirmationDialog("Discard changes?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(isDirty)
        .sheetFrame(minWidth: 460, minHeight: 560)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if isDirty { confirmsDiscard = true } else { dismiss() }
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save", action: save)
                .disabled(!canSave)
                .ninaConfirmTint()
        }
    }

    private var valueSection: some View {
        Section {
            BigNumberEntry(text: $bodyFat, unit: "%", label: "Body fat in percent", step: 0.1, stepText: "0.1",
                           placeholder: BodySheetNumber.text(0), isInvalid: bodyFatIsInvalid,
                           focusOnAppear: record == nil, onSameAsLast: nil) { (delta: Double) in
                bodyFat = BodySheetNumber.stepped(bodyFat, by: delta, fallback: nil, range: BodySheetAssessment.bodyFatRange)
            }
            .onSubmit(save)
            .padding(.vertical, NinaSpace.xs)
        } header: {
            Text("Body fat")
        } footer: {
            if bodyFatIsInvalid {
                Text(verbatim: "Body fat from 2 to 70 % only – a typo?")
                    .foregroundStyle(NinaColor.alertInk)
            }
        }
        .ninaRowSurface()
    }

    private var methodSection: some View {
        Section {
            Picker("Method", selection: $method) {
                ForEach(BodySheetAssessment.methods) { method in
                    Text(BodySheetAssessment.label(method)).tag(method)
                }
            }
            if BodySheetAssessment.usesDevice(method) {
                TextField("Device", text: $device, prompt: Text(method == .scan3D ? "Device, e.g. Styku" : "Device, e.g. InBody 570"))
            }
        } header: {
            Text("How it was measured")
                .info(BodyPageInfo.methods)
        } footer: {
            methodFooter
        }
        .ninaRowSurface()
    }

    private var methodFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(errorText)
            Text("Each method – and each device – is its own series; Nina never mixes or compares them.")
            if record == nil, context?.isFirst == true {
                Text(BodyFatSeries.firstUseTip)
            }
        }
    }

    private var errorText: String {
        guard method.errorBand != nil else { return "\(method.title): the error is unknown." }
        return "\(method.title): typically \(method.errorText) body-fat points either way."
    }

    @ViewBuilder
    private var compositionSection: some View {
        if let point {
            Section {
                LabeledContent("Fat mass", value: Fmt.kilograms(point.composition.fatKg))
                LabeledContent("Lean mass", value: Fmt.kilograms(point.composition.leanKg))
            } header: {
                Text("Body composition")
            } footer: {
                Text(BodySheetAssessment.weightText(point.weight))
            }
            .ninaRowSurface()
        } else if bodyFatValue != nil, context != nil {
            Section {
                Text("Log a weigh-in to see your fat and lean mass.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("Body composition")
            }
            .ninaRowSurface()
        }
    }

    private var deviceValuesSection: some View {
        Section {
            BodySheetNumberRow(title: "Lean mass", unit: "kg", text: $leanKg)
            BodySheetNumberRow(title: "Fat mass", unit: "kg", text: $fatKg)
            BodySheetNumberRow(title: "Bone mass", unit: "kg", text: $boneKg)
        } header: {
            Text("From the device (optional)")
        } footer: {
            Text("When your scan shows lean and fat mass, Nina uses them instead of working them out from your weight. Bone mass only when the scan lists it apart from lean mass (DEXA).")
        }
        .ninaRowSurface()
    }

    private var detailsSection: some View {
        Section {
            DatePicker("When", selection: $time)
            TextField("Note", text: $note, prompt: Text("Note"), axis: .vertical)
        }
        .ninaRowSurface()
    }

    private var deleteSection: some View {
        Section {
            Button("Delete Assessment", systemImage: "trash", role: .destructive) {
                if let record { app.trash(record) }
                dismiss()
            }
        }
        .ninaRowSurface()
    }

    // MARK: Loading and saving

    private func load() {
        guard context == nil else { return }
        let loaded = BodySheetAssessmentContext.load(app: app, editing: record)
        context = loaded
        guard record == nil else { return }
        method = loaded.defaultMethod
        device = loaded.devices[loaded.defaultMethod] ?? ""
        setAutomaticConditions(loaded)
        // A new assessment: the big number takes the focus itself (`valueSection`).
    }

    /// A new assessment takes the device last used with the method.
    private func methodChanged() {
        guard record == nil, let context else { return }
        device = context.devices[method] ?? ""
    }

    /// Morning and fasted before the cutoff with nothing eaten logged yet, else later; only
    /// until the person taps a condition, and never for an edited record.
    private func setAutomaticConditions(_ loaded: BodySheetAssessmentContext? = nil) {
        guard !conditionsEdited, let assessment = loaded ?? self.context else { return }
        let eaten = app.store.bodySheetHasEaten(on: assessment.day(for: time), before: time)
        conditions = BodyProtocol.automatic(at: time, cutoffMinutes: assessment.cutoffMinutes, hasEaten: eaten,
                                            calendar: assessment.calendar)
    }

    private func save() {
        // Once only: Return in the field and the Save button can both arrive (a Mac keyboard).
        guard let fat = bodyFatValue, !massIsInvalid, !isSaved else { return }
        isSaved = true
        let assessment = context ?? BodySheetAssessmentContext.load(app: app, editing: record)
        let values = BodySheetAssessment.values(base: record?.bodyValues ?? BodyValues(), bodyFat: fat,
                                                leanKg: BodySheetNumber.parse(leanKg), fatKg: BodySheetNumber.parse(fatKg),
                                                boneKg: BodySheetNumber.parse(boneKg))
        let unknown = record.map { BodySheetConditions.unknownTags($0.conditions) } ?? []
        let draft = BodyMeasurementDraft(day: assessment.day(for: time), time: time, kind: .assessment, values: values,
                                         method: method, device: deviceName,
                                         conditions: BodySheetConditions.encode(conditions, keeping: unknown),
                                         note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        app.saveMeasurement(draft, editing: record)
        dismiss()
    }
}
