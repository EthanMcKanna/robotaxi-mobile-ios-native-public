//
//  VehicleSpottingView.swift
//  Robotaxi Tracker
//
//  Form for submitting new vehicle sightings with AI autofill.
//  Photo-first flow: user uploads photo, AI analyzes, then form appears.
//

import SwiftUI
import PhotosUI

struct VehicleSpottingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthService.self) private var authService
    @Environment(\.appLayoutContext) private var layout

    // View state
    @State private var currentStep: SubmissionStep = .photo

    // Photo state
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var photoData: [Data] = []
    @State private var isAnalyzing = false

    // Form state
    @State private var plateNumber = ""
    @State private var selectedProvider: VehicleProvider = LocalPreferences.defaultProvider()
    @State private var selectedColor: TeslaExteriorColor = .pearlWhite
    @State private var selectedInteriorColor: TeslaInteriorColor = .black
    @State private var selectedVehicleModel: TeslaVehicleModel = .modelY
    @State private var selectedServiceArea: ServiceArea?
    @State private var serviceAreas: [ServiceArea] = []
    @State private var isLoadingAreas = true

    // AI state
    @State private var aiAnalysis: VehicleAnalysisResult?
    @State private var aiFilledFields: Set<String> = []
    @State private var skippedAIDetection = false

    // Plate check state
    @State private var plateCheckResult: PlateCheckResponse?
    @State private var isCheckingPlate = false
    @State private var plateCheckTask: Task<Void, Never>?

    // UI state
    @State private var isSubmitting = false
    @State private var showSuccess = false
    @State private var errorMessage: String?

    // Sighting mode state (for existing vehicles)
    @State private var isRecordingSighting = false
    @State private var sightingSuccessMessage: String?
    @State private var existingVehicleId: String?  // Stored separately for reliability
    @State private var spottedDate: Date = Date()

    enum SubmissionStep {
        case photo
        case analyzing
        case form
    }

    private var plateValidationState: PlateValidationState {
        let cleaned = plateNumber.replacingOccurrences(of: " ", with: "").uppercased()

        if cleaned.isEmpty {
            return .empty
        }

        let isValidChars = cleaned.allSatisfy { $0.isLetter || $0.isNumber }
        if !isValidChars {
            return .invalid
        }

        // Check API result
        if isCheckingPlate {
            return .checking
        }

        if let result = plateCheckResult {
            switch result.status {
            case .available:
                return .available
            case .inFleet:
                return .inFleet
            case .pending:
                return .pending
            case .invalid:
                return .invalid
            }
        }

        return .valid
    }

    enum PlateValidationState {
        case empty, invalid, valid, checking, available, inFleet, pending

        var color: Color {
            switch self {
            case .empty: return Theme.Colors.border
            case .invalid: return Theme.Colors.highDemand
            case .valid, .checking: return Theme.Colors.border
            case .available: return Theme.Colors.available
            case .inFleet: return .blue
            case .pending: return Theme.Colors.busy
            }
        }

        var icon: String? {
            switch self {
            case .empty, .checking: return nil
            case .invalid: return "xmark.circle.fill"
            case .valid, .available: return "checkmark.circle.fill"
            case .inFleet: return "car.fill"
            case .pending: return "clock.fill"
            }
        }

        var message: String? {
            switch self {
            case .available: return "New plate - ready to submit!"
            case .inFleet: return "Already in the fleet"
            case .pending: return "Already in review queue"
            case .invalid: return nil
            default: return nil
            }
        }

        var canSubmit: Bool {
            self == .available
        }
    }

    private var canSubmit: Bool {
        if isRecordingSighting {
            // For sightings: just need photo and the stored vehicle ID
            return !photoData.isEmpty &&
                   !isSubmitting &&
                   existingVehicleId != nil
        } else {
            // For new vehicles: need plate available, service area, and photo
            return plateValidationState.canSubmit &&
                   selectedServiceArea != nil &&
                   !photoData.isEmpty &&
                   !isSubmitting
        }
    }

    var body: some View {
        ZStack {
            Theme.Colors.background
                .ignoresSafeArea()

            if showSuccess {
                successView
            } else {
                switch currentStep {
                case .photo:
                    photoUploadView
                case .analyzing:
                    analyzingView
                case .form:
                    formView
                }
            }
        }
        .navigationTitle(currentStep == .photo ? "Add Photo" : (isRecordingSighting ? "Record Sighting" : "Vehicle Details"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.Colors.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            if currentStep == .form {
                ToolbarItem(placement: .topBarTrailing) {
                    submitButton
                }
            }
        }
        .alert("Error", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage ?? "An error occurred")
        }
        .task {
            await loadServiceAreas()
        }
        .onChange(of: selectedPhotos) { _, newPhotos in
            Task {
                await loadPhotos(from: newPhotos)
            }
        }
        .onChange(of: plateNumber) { _, _ in
            checkPlateDebounced()
        }
        .onChange(of: selectedProvider) { _, _ in
            plateCheckResult = nil
            existingVehicleId = nil
            isRecordingSighting = false
            checkPlateDebounced()
            applyDefaultServiceAreaSelection()
        }
    }

    // MARK: - Photo Upload View (Full Screen)

    private var photoUploadView: some View {
        AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: Theme.Spacing.xl) {
                    // Icon
                    ZStack {
                        Circle()
                            .fill(Theme.Colors.glass)
                            .frame(width: 100, height: 100)

                        Image(systemName: "camera.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }

                    VStack(spacing: Theme.Spacing.sm) {
                        Text("Take a Photo")
                            .font(Theme.Typography.title2)
                            .foregroundStyle(Theme.Colors.textPrimary)

                        Text("Snap a photo of the vehicle and we'll auto-detect the details")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Theme.Spacing.xl)
                    }
                }

                Spacer()

                // Upload button
                PhotosPicker(
                    selection: $selectedPhotos,
                    maxSelectionCount: 3,
                    matching: .images
                ) {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 18))
                        Text("Choose Photo")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.large))
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xl)

                // Skip option
                Button {
                    skippedAIDetection = true
                    withAnimation(Theme.Animation.normal) {
                        currentStep = .form
                    }
                } label: {
                    Text("Skip AI detection")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.bottom, Theme.Spacing.xxxl)
            }
        }
    }

    // MARK: - Analyzing View

    private var analyzingView: some View {
        AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
            VStack(spacing: Theme.Spacing.xl) {
                Spacer()

                // Photo preview with shimmer
                if let firstPhoto = photoData.first, let uiImage = UIImage(data: firstPhoto) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 200, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                                .fill(
                                    LinearGradient(
                                        colors: [.clear, .white.opacity(0.2), .clear],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .mask(
                                    RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                                )
                                .offset(x: isAnalyzing ? 300 : -300)
                                .animation(.linear(duration: 1.5).repeatForever(autoreverses: false), value: isAnalyzing)
                        }
                        .clipped()
                }

                VStack(spacing: Theme.Spacing.sm) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ProgressView()
                            .tint(Theme.Colors.textSecondary)
                        Text("Analyzing photo...")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.Colors.textPrimary)
                    }

                    Text("Detecting vehicle info")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.Colors.textMuted)
                }

                Spacer()
            }
        }
    }

    // MARK: - Form View

    private var formView: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                if layout.isExpanded {
                    HStack(alignment: .top, spacing: Theme.Spacing.lg) {
                        VStack(spacing: Theme.Spacing.xl) {
                            photoPreviewSection

                            if !isRecordingSighting {
                                providerSection
                            }

                            plateSection

                            if isRecordingSighting {
                                spottedDateSection
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        VStack(spacing: Theme.Spacing.xl) {
                            if !isRecordingSighting && selectedProvider == .tesla {
                                vehicleDetailsSection
                            }

                            if !isRecordingSighting {
                                serviceAreaSection
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .padding(Theme.Spacing.lg)
                } else {
                    VStack(spacing: Theme.Spacing.xl) {
                        // Photo preview (always shown, required)
                        photoPreviewSection

                        // Provider selection (not needed in sighting mode)
                        if !isRecordingSighting {
                            providerSection
                        }

                        // Plate number
                        plateSection

                        // Spotted date (only in sighting mode)
                        if isRecordingSighting {
                            spottedDateSection
                        }

                        // Vehicle details (Tesla only, not in sighting mode)
                        if !isRecordingSighting && selectedProvider == .tesla {
                            vehicleDetailsSection
                        }

                        // Service area (not needed in sighting mode)
                        if !isRecordingSighting {
                            serviceAreaSection
                        }

                        Spacer(minLength: 100)
                    }
                    .padding(Theme.Spacing.lg)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Photo Preview Section

    private var photoPreviewSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                HStack(spacing: 4) {
                    Text("Photo")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Text("*")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.highDemand)
                }

                Spacer()

                if !aiFilledFields.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10))
                        Text("\(aiFilledFields.count) detected")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(Theme.Colors.available)
                }
            }

            if photoData.isEmpty {
                PhotosPicker(
                    selection: $selectedPhotos,
                    maxSelectionCount: 3,
                    matching: .images
                ) {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 16))
                        Text("Add vehicle photo")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundStyle(Theme.Colors.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(Theme.Spacing.lg)
                    .background(Theme.Colors.glass)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                            .strokeBorder(Theme.Colors.highDemand.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5]))
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(photoData.indices, id: \.self) { index in
                            if let uiImage = UIImage(data: photoData[index]) {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 72, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))

                                    Button {
                                        withAnimation {
                                            photoData.remove(at: index)
                                            if index < selectedPhotos.count {
                                                selectedPhotos.remove(at: index)
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 18))
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .offset(x: 4, y: -4)
                                }
                            }
                        }

                        if photoData.count < 3 {
                            PhotosPicker(
                                selection: $selectedPhotos,
                                maxSelectionCount: 3 - photoData.count,
                                matching: .images
                            ) {
                                VStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 18))
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }
                                .frame(width: 72, height: 72)
                                .background(Theme.Colors.glass)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                                .overlay {
                                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                        .strokeBorder(Theme.Colors.border, style: StrokeStyle(lineWidth: 1, dash: [5]))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Provider Section

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Text("Provider")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

                if aiFilledFields.contains("provider") {
                    confidenceBadge
                }
            }

            HStack(spacing: Theme.Spacing.sm) {
                ForEach(VehicleProvider.allCases, id: \.self) { provider in
                    ProviderLogoChip(
                        provider: provider,
                        isSelected: selectedProvider == provider
                    ) {
                        withAnimation(Theme.Animation.fast) {
                            selectedProvider = provider
                            selectedServiceArea = nil
                            aiFilledFields.remove("provider")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Plate Section

    private var plateSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Text("License Plate")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

                if aiFilledFields.contains("plate") {
                    confidenceBadge
                }
            }

            HStack(spacing: Theme.Spacing.sm) {
                TextField("Enter plate number", text: $plateNumber)
                    .font(.system(size: 16, weight: .medium, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: plateNumber) { _, newValue in
                        if aiFilledFields.contains("plate") && !newValue.isEmpty {
                            aiFilledFields.remove("plate")
                        }
                    }

                if isCheckingPlate {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(Theme.Colors.textMuted)
                } else if let icon = plateValidationState.icon {
                    Image(systemName: icon)
                        .foregroundStyle(plateValidationState.color)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(Theme.Spacing.md)
            .background(Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                    .strokeBorder(plateValidationState.color.opacity(0.5), lineWidth: 1)
            }

            // Status message
            if isRecordingSighting {
                HStack(spacing: 4) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 11))
                    Text("Recording sighting for this vehicle")
                        .font(.system(size: 12))
                }
                .foregroundStyle(Theme.Colors.available)
            } else if let message = plateValidationState.message {
                HStack(spacing: 4) {
                    if let icon = plateValidationState.icon {
                        Image(systemName: icon)
                            .font(.system(size: 11))
                    }
                    Text(message)
                        .font(.system(size: 12))
                }
                .foregroundStyle(plateValidationState.color)
            } else if plateValidationState == .invalid {
                Text("Plates can only include letters and numbers")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.highDemand)
            }
        }
        .animation(Theme.Animation.fast, value: plateValidationState)
        .animation(Theme.Animation.fast, value: isRecordingSighting)
    }

    // MARK: - Spotted Date Section

    private var spottedDateSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Date Spotted")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)

            DatePicker(
                "Date",
                selection: $spottedDate,
                in: ...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .labelsHidden()
            .tint(.white)
            .padding(Theme.Spacing.md)
            .background(Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
        }
    }

    // MARK: - Vehicle Details Section

    private var vehicleDetailsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            // Vehicle Model
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack {
                    Text("Vehicle Model")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.textSecondary)

                    if aiFilledFields.contains("vehicleModel") {
                        confidenceBadge
                    }
                }

                HStack(spacing: Theme.Spacing.sm) {
                    ForEach(TeslaVehicleModel.allCases, id: \.self) { model in
                        SelectionChip(
                            label: model.displayName,
                            isSelected: selectedVehicleModel == model
                        ) {
                            withAnimation(Theme.Animation.fast) {
                                selectedVehicleModel = model
                                aiFilledFields.remove("vehicleModel")
                            }
                        }
                    }
                }
            }

            // Exterior Color
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack {
                    Text("Exterior Color")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.textSecondary)

                    if aiFilledFields.contains("color") {
                        confidenceBadge
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(TeslaExteriorColor.allCases) { color in
                            SelectionChip(
                                label: color.displayName,
                                isSelected: selectedColor == color
                            ) {
                                withAnimation(Theme.Animation.fast) {
                                    selectedColor = color
                                    aiFilledFields.remove("color")
                                }
                            }
                        }
                    }
                }
            }

            // Interior Color
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                Text("Interior Color")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

                HStack(spacing: Theme.Spacing.sm) {
                    ForEach(TeslaInteriorColor.allCases) { color in
                        SelectionChip(
                            label: color.displayName,
                            isSelected: selectedInteriorColor == color
                        ) {
                            withAnimation(Theme.Animation.fast) {
                                selectedInteriorColor = color
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Service Area Section

    private var serviceAreaSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: 4) {
                Text("Location")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text("*")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Colors.highDemand)

                if aiFilledFields.contains("location") {
                    confidenceBadge
                }
            }

            if isLoadingAreas {
                HStack(spacing: Theme.Spacing.sm) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(Theme.Colors.textMuted)
                    Text("Loading areas...")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(Theme.Spacing.lg)
                .background(Theme.Colors.glass)
                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            } else {
                let filteredAreas = serviceAreas.filter { $0.provider == selectedProvider }

                if filteredAreas.isEmpty {
                    Text("No service areas available")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(Theme.Spacing.lg)
                        .background(Theme.Colors.glass)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Spacing.sm) {
                            ForEach(filteredAreas, id: \.id) { area in
                                SelectionChip(
                                    label: area.name,
                                    isSelected: selectedServiceArea?.id == area.id
                                ) {
                                    withAnimation(Theme.Animation.fast) {
                                        selectedServiceArea = area
                                        aiFilledFields.remove("location")
                                    }
                                }
                            }
                        }
                    }

                    if selectedServiceArea == nil {
                        Text("Please select a location")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.Colors.highDemand)
                    }
                }
            }
        }
    }

    // MARK: - Confidence Badge

    private var confidenceBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
                .font(.system(size: 9))
            Text("AI")
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(Theme.Colors.available)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Theme.Colors.available.opacity(0.15))
        .clipShape(Capsule())
    }

    // MARK: - Success View

    private var successView: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.Colors.available.opacity(0.1))
                    .frame(width: 100, height: 100)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(Theme.Colors.available)
            }

            VStack(spacing: Theme.Spacing.sm) {
                Text(sightingSuccessMessage != nil ? "Sighting Recorded!" : "Submitted!")
                    .font(Theme.Typography.title2)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(sightingSuccessMessage ?? "Your vehicle spotting is being reviewed.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    // MARK: - Submit Button

    @ViewBuilder
    private var submitButton: some View {
        let isEnabled = canSubmit

        Button {
            if isRecordingSighting {
                submitSpotting()
            } else {
                submitVehicle()
            }
        } label: {
            if isSubmitting {
                ProgressView()
                    .tint(Theme.Colors.textPrimary)
            } else {
                Text("Submit")
                    .fontWeight(.semibold)
                    .foregroundStyle(isEnabled ? Theme.Colors.textPrimary : Theme.Colors.textMuted)
            }
        }
        .disabled(!isEnabled)
        .id("submit-\(isRecordingSighting)-\(photoData.count)-\(existingVehicleId ?? "none")")
    }

    // MARK: - Helpers

    private func checkPlateDebounced() {
        plateCheckTask?.cancel()
        plateCheckResult = nil

        let cleaned = plateNumber.replacingOccurrences(of: " ", with: "").uppercased()
        print("[VehicleSpotting] checkPlateDebounced: plate='\(cleaned)', length=\(cleaned.count)")

        guard !cleaned.isEmpty else {
            print("[VehicleSpotting] Empty plate, clearing sighting mode")
            existingVehicleId = nil
            isRecordingSighting = false
            return
        }

        guard cleaned.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            print("[VehicleSpotting] Invalid plate characters, clearing sighting mode")
            // Invalid plate characters - clear sighting mode
            existingVehicleId = nil
            isRecordingSighting = false
            return
        }

        print("[VehicleSpotting] Valid plate, starting API check...")
        isCheckingPlate = true

        plateCheckTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms debounce

            guard !Task.isCancelled else {
                print("[VehicleSpotting] Task was cancelled")
                return
            }

            do {
                print("[VehicleSpotting] Calling checkPlate API for '\(cleaned)' provider=\(selectedProvider.rawValue)")
                let result = try await APIClient.shared.checkPlate(cleaned, provider: selectedProvider)
                print("[VehicleSpotting] Plate check result: status=\(result.status), message=\(result.message ?? "nil"), vehicleId=\(result.vehicle?.id ?? "nil"), hasVehicle=\(result.vehicle != nil)")
                await MainActor.run {
                    plateCheckResult = result
                    isCheckingPlate = false
                    // Auto-switch to sighting mode if vehicle is already in fleet
                    print("[VehicleSpotting] Checking if inFleet: status==inFleet? \(result.status == .inFleet), vehicle?.id? \(result.vehicle?.id ?? "nil")")
                    if result.status == .inFleet {
                        if let vehicleId = result.vehicle?.id {
                            print("[VehicleSpotting] SUCCESS: Setting sighting mode with vehicleId=\(vehicleId)")
                            existingVehicleId = vehicleId
                            isRecordingSighting = true
                        } else {
                            // Vehicle is in fleet but ID is missing from API response
                            // This means the backend needs to be deployed with the id field
                            print("[VehicleSpotting] WARNING: Vehicle is in fleet but no ID returned from API. Backend deployment needed.")
                            existingVehicleId = nil
                            isRecordingSighting = false
                        }
                    } else {
                        print("[VehicleSpotting] Not in fleet (status=\(result.status)), clearing sighting mode")
                        existingVehicleId = nil
                        isRecordingSighting = false
                    }
                }
            } catch {
                print("[VehicleSpotting] Plate check error: \(error)")
                await MainActor.run {
                    isCheckingPlate = false
                    existingVehicleId = nil
                }
            }
        }
    }

    private func loadServiceAreas() async {
        isLoadingAreas = true
        do {
            let areas = try await ConvexService.shared.fetchServiceAreas()
            await MainActor.run {
                serviceAreas = areas
                applyDefaultServiceAreaSelection()
            }
        } catch {
            print("Failed to load service areas: \(error)")
        }
        isLoadingAreas = false
    }

    private func applyDefaultServiceAreaSelection() {
        guard selectedServiceArea == nil || selectedServiceArea?.provider != selectedProvider else { return }
        if let preferredSlug = LocalPreferences.defaultServiceAreaSlug(for: selectedProvider),
           let preferred = serviceAreas.first(where: { $0.provider == selectedProvider && $0.slug == preferredSlug }) {
            selectedServiceArea = preferred
        } else {
            selectedServiceArea = serviceAreas.first(where: { $0.provider == selectedProvider })
        }
    }

    private func loadPhotos(from items: [PhotosPickerItem]) async {
        var newData: [Data] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                newData.append(data)
            }
        }

        await MainActor.run {
            photoData = newData

            // Only run AI analysis if user didn't skip and we're still on photo step
            if !newData.isEmpty && !skippedAIDetection && currentStep == .photo {
                currentStep = .analyzing
                isAnalyzing = true

                Task {
                    await analyzeFirstPhoto()
                }
            }
        }
    }

    // MARK: - AI Analysis

    private func analyzeFirstPhoto() async {
        guard let firstPhotoData = photoData.first else {
            await MainActor.run {
                currentStep = .form
                isAnalyzing = false
            }
            return
        }

        do {
            let response = try await APIClient.shared.analyzeImage(firstPhotoData)

            await MainActor.run {
                isAnalyzing = false

                if response.success, let result = response.data {
                    aiAnalysis = result
                    applyAIResults(result)
                }

                withAnimation(Theme.Animation.normal) {
                    currentStep = .form
                }
            }
        } catch {
            await MainActor.run {
                isAnalyzing = false
                withAnimation(Theme.Animation.normal) {
                    currentStep = .form
                }
            }
        }
    }

    private func applyAIResults(_ result: VehicleAnalysisResult) {
        aiFilledFields.removeAll()

        if let plate = result.plateNumber, !plate.isEmpty {
            plateNumber = plate.uppercased()
            aiFilledFields.insert("plate")
        }

        if let providerStr = result.provider {
            if providerStr.lowercased() == "tesla" {
                selectedProvider = .tesla
                aiFilledFields.insert("provider")
            } else if providerStr.lowercased() == "waymo" {
                selectedProvider = .waymo
                aiFilledFields.insert("provider")
            }
        }

        if selectedProvider == .tesla, let modelStr = result.vehicleModel {
            if modelStr.lowercased().contains("cybercab") {
                selectedVehicleModel = .cybercab
                aiFilledFields.insert("vehicleModel")
            } else {
                selectedVehicleModel = .modelY
                aiFilledFields.insert("vehicleModel")
            }
        }

        if let color = TeslaExteriorColor.from(aiColorName: result.exteriorColor) {
            selectedColor = color
            aiFilledFields.insert("color")
        }

        if let location = result.location {
            let matchedArea = serviceAreas.first { area in
                area.slug.lowercased() == location.lowercased() ||
                area.name.lowercased().contains(location.lowercased())
            }
            if let area = matchedArea, area.provider == selectedProvider {
                selectedServiceArea = area
                aiFilledFields.insert("location")
            }
        }
    }

    private func submitVehicle() {
        guard let serviceArea = selectedServiceArea else { return }
        isSubmitting = true

        Task {
            do {
                var imageUrls: [String] = []
                for data in photoData {
                    let uploadResponse = try await APIClient.shared.uploadImage(data)
                    if let url = uploadResponse.url {
                        imageUrls.append(url)
                    } else if let error = uploadResponse.error {
                        throw AIUploadError.serverError(error)
                    }
                }

                let request = VehicleSubmissionRequest(
                    plateNumber: plateNumber.replacingOccurrences(of: " ", with: "").uppercased(),
                    color: selectedProvider == .tesla ? selectedColor.rawValue : nil,
                    interiorColor: selectedProvider == .tesla ? selectedInteriorColor.rawValue : nil,
                    serviceAreaId: serviceArea.id,
                    submitterNotes: nil,
                    imageUrls: imageUrls,
                    provider: selectedProvider.rawValue,
                    vehicleModel: selectedProvider == .tesla ? selectedVehicleModel.rawValue : nil
                )

                let response = try await APIClient.shared.submitVehicle(request)

                await MainActor.run {
                    if response.success == true {
                        AppReviewService.trackPositiveContribution(weight: 2)
                        withAnimation(Theme.Animation.normal) {
                            showSuccess = true
                        }
                    } else {
                        errorMessage = response.error ?? "Failed to submit vehicle"
                    }
                    isSubmitting = false
                }
            } catch APIError.unauthorized {
                await MainActor.run {
                    errorMessage = "Please sign in to submit a vehicle"
                    isSubmitting = false
                }
            } catch AIUploadError.serverError(let message) {
                await MainActor.run {
                    errorMessage = "Photo upload failed: \(message)"
                    isSubmitting = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isSubmitting = false
                }
            }
        }
    }

    private func submitSpotting() {
        guard let vehicleId = existingVehicleId else {
            errorMessage = "Vehicle ID not found"
            return
        }

        isSubmitting = true

        Task {
            do {
                // Upload photos first
                var imageUrls: [String] = []
                for data in photoData {
                    let uploadResponse = try await APIClient.shared.uploadImage(data)
                    if let url = uploadResponse.url {
                        imageUrls.append(url)
                    } else if let error = uploadResponse.error {
                        throw AIUploadError.serverError(error)
                    }
                }

                // Format the spotted date as YYYY-MM-DD
                let dateFormatter = DateFormatter()
                dateFormatter.dateFormat = "yyyy-MM-dd"
                let formattedDate = dateFormatter.string(from: spottedDate)

                // Submit the spotting
                let request = SpottingRequest(
                    vehicleId: vehicleId,
                    spottedDate: formattedDate,
                    imageUrls: imageUrls,
                    locationNotes: nil
                )

                let response = try await APIClient.shared.submitSpotting(request)

                await MainActor.run {
                    if response.success == true {
                        AppReviewService.trackPositiveContribution(weight: 2)
                        sightingSuccessMessage = response.message ?? "Your sighting has been recorded."
                        withAnimation(Theme.Animation.normal) {
                            showSuccess = true
                        }
                    } else {
                        errorMessage = response.error ?? "Failed to submit sighting"
                    }
                    isSubmitting = false
                }
            } catch APIError.unauthorized {
                await MainActor.run {
                    errorMessage = "Please sign in to submit a sighting"
                    isSubmitting = false
                }
            } catch AIUploadError.serverError(let message) {
                await MainActor.run {
                    errorMessage = "Photo upload failed: \(message)"
                    isSubmitting = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isSubmitting = false
                }
            }
        }
    }
}

// MARK: - Supporting Views

struct ProviderLogoChip: View {
    let provider: VehicleProvider
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(provider == .tesla ? "tesla-logo" : "waymo-logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
                Text(provider.displayName)
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundStyle(isSelected ? .black : Theme.Colors.textSecondary)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
            .background(isSelected ? Color.white : Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .overlay {
                if !isSelected {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                        .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct SelectionChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isSelected ? .black : Theme.Colors.textSecondary)
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, Theme.Spacing.sm)
                .background(isSelected ? Color.white : Theme.Colors.glass)
                .clipShape(Capsule())
                .overlay {
                    if !isSelected {
                        Capsule()
                            .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        VehicleSpottingView()
    }
    .environment(AuthService.shared)
    .preferredColorScheme(.dark)
}
