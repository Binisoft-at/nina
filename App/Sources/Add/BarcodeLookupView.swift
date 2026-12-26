import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// Scan (iPhone, iPad: `BarcodeCamera`) or type a barcode: your own food with that barcode, else
/// Open Food Facts, else create the food yourself. Nothing is saved before you check the values,
/// and creating the food leads straight to its amount page in this sheet.
struct BarcodeLookupView: View {
    let day: DayKey
    let meal: String?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var state: LookupState = .idle
    @State private var path: [BarcodeRoute] = []
    @State private var chosenMeal = ""
    /// A new value starts the camera again (Scan Again, back from the amount page).
    @State private var scanID = UUID()
    /// Counts scanned codes, for the success tap.
    @State private var scans = 0
    #if os(iOS)
    /// This sheet's hold on the app's barcode camera (`BarcodeCapture.scanner`), from its first run.
    @State private var cameraOwner: Int?
    @State private var cameraFailed = false
    @State private var cameraAccess = BarcodeCameraAccess.current
    #endif

    enum LookupState: Equatable {
        case idle, searching
        case found(FoodDraft)
        case notFound(String)
        case problem(String)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                #if os(iOS)
                if BarcodeCamera.isAvailable, state == .idle {
                    scannerSection
                }
                #endif
                Section {
                    HStack {
                        TextField("Barcode (EAN)", text: $code)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .onSubmit { Task { await lookup(code) } }
                        Button("Look Up") { Task { await lookup(code) } }
                            .disabled(code.filter(\.isNumber).count < 6 || state == .searching)
                    }
                } footer: {
                    Text("Products come from Open Food Facts, a free database anyone can improve (data under the ODbL licence).")
                }
                .ninaRowSurface()
                resultSection
            }
            .formStyle(.grouped)
            .ninaListSurface()
            .navigationTitle("Barcode")
            .inlineNavigationTitle()
            .navigationDestination(for: BarcodeRoute.self) { route in
                destination(route)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .onAppear {
                if chosenMeal.isEmpty { chosenMeal = meal ?? app.suggestedMeal().id }
            }
            .onChange(of: path) { _, newPath in
                // Back from the amount page: the camera starts again.
                if newPath.isEmpty { scanID = UUID() }
            }
            .sensoryFeedback(.success, trigger: scans)
            #if os(iOS)
            .task(id: CameraRun(wanted: wantsCamera, id: scanID)) { await runCamera(wantsCamera) }
            .onDisappear {
                stopCamera()
            }
            #endif
        }
        .sheetFrame(minWidth: 520, minHeight: 560)
    }

    #if os(iOS)
    private var scannerSection: some View {
        Section {
            BarcodeCameraView(capture: capture, access: cameraAccess, failed: cameraFailed)
                .frame(height: 260)
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .listRowInsets(EdgeInsets())
        } footer: {
            Text("Hold the barcode inside the frame.")
        }
        .ninaRowSurface()
    }

    /// The camera runs while the scanner shows and nothing is pushed over it.
    private var wantsCamera: Bool {
        BarcodeCamera.isAvailable && state == .idle && path.isEmpty
    }

    private struct CameraRun: Equatable {
        let wanted: Bool
        let id: UUID
    }

    /// The app's barcode camera (set up once, kept between sheets); nil without one.
    private var capture: BarcodeCapture? {
        BarcodeCamera.isAvailable ? BarcodeCapture.scanner : nil
    }

    /// Asks for the camera the first time, then starts it (or stops it when it isn't wanted).
    private func runCamera(_ wanted: Bool) async {
        guard wanted else {
            stopCamera()
            return
        }
        if cameraAccess == .unknown { cameraAccess = await BarcodeCameraAccess.ask() }
        guard cameraAccess == .granted, !Task.isCancelled, let camera = capture else { return }
        let owner = cameraOwner ?? camera.claim()
        cameraOwner = owner
        camera.onFound = { payload in
            code = payload
            scans += 1
            Task { await lookup(payload) }
        }
        let started = await camera.start(for: owner)
        // A newer run (Scan Again, a code read, the sheet closing) has taken over.
        guard !Task.isCancelled else { return }
        cameraFailed = !started
        AppLog.info("Barcode camera: \(started ? "running" : "couldn't start")", category: "barcode")
    }

    /// Stops the camera – while this sheet still holds it.
    private func stopCamera() {
        if let cameraOwner { capture?.stop(for: cameraOwner) }
    }
    #endif

    @ViewBuilder
    private func destination(_ route: BarcodeRoute) -> some View {
        switch route {
        case .portion(let record):
            PortionView(record: record, mode: .log(day: day, meal: chosenMeal), day: day, meal: $chosenMeal) { _ in
                dismiss()
            }
        case .newFood(let request):
            FoodEditor(food: nil, draft: request.draft) { record in
                path = [.portion(record)]
            }
        }
    }

    /// Back to the camera for the next product (iPhone).
    @ViewBuilder
    private var scanAgainButton: some View {
        #if os(iOS)
        if BarcodeCamera.isAvailable {
            Button("Scan Again", systemImage: "barcode.viewfinder") {
                state = .idle
                code = ""
                scanID = UUID()
            }
        }
        #endif
    }

    @ViewBuilder
    private var resultSection: some View {
        switch state {
        case .idle:
            EmptyView()
        case .searching:
            Section { HStack { ProgressView(); Text("Looking up \(code)…").foregroundStyle(.secondary) } }
                .ninaRowSurface()
        case .found(let draft):
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(draft.name).font(.headline)
                    if !draft.brand.isEmpty { Text(draft.brand).font(.subheadline).foregroundStyle(.secondary) }
                    Text("Per 100 \(draft.unit.symbol): \(Fmt.energy(draft.nutrients.energy)) · P \(Fmt.nutrient(draft.nutrients[.protein], .protein)) · C \(Fmt.nutrient(draft.nutrients[.carbs], .carbs)) · F \(Fmt.nutrient(draft.nutrients[.fat], .fat))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Save and Log", systemImage: "checkmark.circle.fill") { save(draft, thenLog: true) }
                Button("Check and Edit First", systemImage: "square.and.pencil") {
                    path.append(.newFood(LogNewFoodRequest(draft: draft)))
                }
                scanAgainButton
            } header: {
                Text("Found")
            } footer: {
                Text("Values come from the community and can be wrong – a quick look at the package helps.")
            }
            .ninaRowSurface()
        case .notFound(let message), .problem(let message):
            Section {
                Text(message)
                Button("Create It from the Label", systemImage: "square.and.pencil") {
                    var draft = FoodDraft(name: "", nutrients: .zero)
                    draft.barcode = code.filter(\.isNumber)
                    path.append(.newFood(LogNewFoodRequest(draft: draft)))
                }
                scanAgainButton
            }
            .ninaRowSurface()
        }
    }

    private func lookup(_ raw: String) async {
        let digits = raw.filter(\.isNumber)
        guard digits.count >= 6 else { return }
        // The same product as a 12-digit UPC-A or a 13-digit EAN with a leading 0.
        let forms = BarcodeScan.variants(digits)
        if let own = app.library.records.first(where: { !$0.barcode.isEmpty && forms.contains($0.barcode) }) {
            path = [.portion(own)]
            return
        }
        state = .searching
        state = await BarcodeService.lookup(digits)
        AppLog.info("Barcode lookup: \(stateName)", category: "barcode")
    }

    private var stateName: String {
        switch state {
        case .found: "found"
        case .notFound: "not found"
        case .problem: "problem"
        default: "–"
        }
    }

    private func save(_ draft: FoodDraft, thenLog: Bool) {
        let food = app.store.saveFood(draft, source: .barcode)
        app.refresh()
        if thenLog { path = [.portion(food.record)] }
    }
}

/// Where the barcode sheet goes: the amount page, or a new food from the label (then its amount page).
private enum BarcodeRoute: Hashable {
    case portion(FoodRecord)
    case newFood(LogNewFoodRequest)
}

/// Open Food Facts requests (one product at a time, on request only) – the barcode sheet's and the
/// food camera's (round 10: with the Nutri-Score letter, information only).
enum BarcodeService {
    /// What a lookup found.
    enum Product: Equatable {
        case found(FoodDraft, NutriScore?)
        case notFound(String)
        case problem(String)

        /// For the App Log: the case only, never the product.
        var logName: String {
            switch self {
            case .found: "found"
            case .notFound: "not found"
            case .problem: "problem"
            }
        }
    }

    /// The product, also under its other forms (`BarcodeScan.variants`: a short UPC-E is known by
    /// its long form) when the code itself isn't known; the answer about the code itself otherwise.
    static func lookup(_ barcode: String) async -> BarcodeLookupView.LookupState {
        switch await product(barcode) {
        case .found(let draft, _): return .found(draft)
        case .notFound(let text): return .notFound(text)
        case .problem(let text): return .problem(text)
        }
    }

    /// `lookup` with the Nutri-Score letter (the food camera's card).
    static func product(_ barcode: String) async -> Product {
        let forms = BarcodeScan.variants(barcode)
        guard let firstForm = forms.first else { return .notFound("That doesn't look like a barcode.") }
        let first = await lookupOne(firstForm)
        guard case .notFound = first else { return first }
        for form in forms.dropFirst() {
            let other = await lookupOne(form)
            if case .found = other { return other }
        }
        return first
    }

    private static func lookupOne(_ barcode: String) async -> Product {
        guard let url = OpenFoodFacts.productURL(barcode: barcode) else { return .notFound("That doesn't look like a barcode.") }
        var request = URLRequest(url: url, timeoutInterval: 15)
        let version = AppVersion.main.marketing
        #if os(iOS)
        let platform = "iOS"
        #else
        let platform = "macOS"
        #endif
        request.setValue(OpenFoodFacts.userAgent(appName: AppInfo.name, version: version, platform: platform), forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                return .notFound("Open Food Facts doesn't know \(barcode) yet.")
            }
            switch OpenFoodFacts.parse(data, barcode: barcode) {
            case .success(let draft): return .found(draft, OpenFoodFacts.nutriScore(data))
            case .failure(.notFound): return .notFound("Open Food Facts doesn't know \(barcode) yet.")
            case .failure(.noNutrition(let name)): return .notFound("\u{201C}\(name)\u{201D} is known, but without nutrition values.")
            case .failure(.unreadable): return .problem("The answer from Open Food Facts couldn't be read.")
            }
        } catch {
            return .problem("No connection to Open Food Facts: \(error.localizedDescription)")
        }
    }
}
