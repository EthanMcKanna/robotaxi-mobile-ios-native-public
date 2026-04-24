//
//  TripLoggingView.swift
//  Robotaxi Tracker
//
//  Form for logging robotaxi trips with mileage tracking.
//  Photo-first flow with AI detection for plate number.
//

import SwiftUI
import PhotosUI

struct TripLoggingView: View {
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
    @State private var milesString = ""
    @State private var tripDate = Date()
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
    @State private var showSubmitVehiclePrompt = false

    // UI state
    @State private var isSubmitting = false
    @State private var showSuccess = false
    @State private var errorMessage: String?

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

        if isCheckingPlate {
            return .checking
        }

        if let result = plateCheckResult {
            switch result.status {
            case .inFleet:
                return .inFleet
            case .available, .pending:
                return .notInFleet
            case .invalid:
                return .invalid
            }
        }

        return .valid
    }

    enum PlateValidationState {
        case empty, invalid, valid, checking, inFleet, notInFleet

        var color: Color {
            switch self {
            case .empty: return Theme.Colors.border
            case .invalid, .notInFleet: return Theme.Colors.highDemand
            case .valid, .checking: return Theme.Colors.border
            case .inFleet: return Theme.Colors.available
            }
        }

        var icon: String? {
            switch self {
            case .empty, .checking: return nil
            case .invalid: return "xmark.circle.fill"
            case .valid: return nil
            case .inFleet: return "checkmark.circle.fill"
            case .notInFleet: return "exclamationmark.circle.fill"
            }
        }

        var canSubmit: Bool {
            self == .inFleet
        }
    }

    enum MilesValidationState {
        case empty, invalid, valid

        var color: Color {
            switch self {
            case .empty: return Theme.Colors.border
            case .invalid: return Theme.Colors.highDemand
            case .valid: return Theme.Colors.available
            }
        }
    }

    private var miles: Double? {
        Double(milesString.replacingOccurrences(of: ",", with: "."))
    }

    private var milesValidation: MilesValidationState {
        if milesString.isEmpty {
            return .empty
        }
        if let m = miles, m > 0 && m < 1000 {
            return .valid
        }
        return .invalid
    }

    private var canSubmit: Bool {
        plateValidationState.canSubmit &&
        milesValidation == .valid &&
        selectedServiceArea != nil &&
        !photoData.isEmpty &&
        !isSubmitting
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
        .navigationTitle(currentStep == .photo ? "Add Photo" : "Trip Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.Colors.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            if currentStep == .form {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        submitTrip()
                    } label: {
                        if isSubmitting {
                            ProgressView()
                                .tint(Theme.Colors.textPrimary)
                        } else {
                            Text("Submit")
                                .fontWeight(.semibold)
                                .foregroundStyle(canSubmit ? Theme.Colors.textPrimary : Theme.Colors.textMuted)
                        }
                    }
                    .disabled(!canSubmit)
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
        .sheet(isPresented: $showSubmitVehiclePrompt) {
            vehicleNotFoundSheet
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
            selectedServiceArea = nil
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

                        Text("Snap a photo of the vehicle and we'll auto-detect the plate number")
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

                    Text("Detecting plate number")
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
                            providerSection
                            plateSection
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        VStack(spacing: Theme.Spacing.xl) {
                            milesSection
                            dateSection
                            serviceAreaSection
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .padding(Theme.Spacing.lg)
                } else {
                    VStack(spacing: Theme.Spacing.xl) {
                        // Photo preview (compact)
                        photoPreviewSection

                        // Provider selection
                        providerSection

                        // Plate number
                        plateSection

                        // Miles
                        milesSection

                        // Trip date
                        dateSection

                        // Service area (required)
                        serviceAreaSection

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
                        Text("Add trip photo")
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
                Text("Vehicle Plate")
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

            // Status messages
            if plateValidationState == .inFleet {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text("Vehicle found in fleet")
                        .font(.system(size: 12))
                }
                .foregroundStyle(Theme.Colors.available)
            } else if plateValidationState == .notInFleet {
                Button {
                    showSubmitVehiclePrompt = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 11))
                        Text("Vehicle not in fleet")
                            .font(.system(size: 12))
                        Text("– Submit it first")
                            .font(.system(size: 12, weight: .medium))
                            .underline()
                    }
                    .foregroundStyle(Theme.Colors.highDemand)
                }
            } else if plateValidationState == .invalid {
                Text("Plates can only include letters and numbers")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.highDemand)
            }
        }
        .animation(Theme.Animation.fast, value: plateValidationState)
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

    // MARK: - Miles Section

    private var milesSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Trip Distance")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)

            HStack(spacing: Theme.Spacing.sm) {
                TextField("0.0", text: $milesString)
                    .font(.system(size: 16, weight: .medium, design: .monospaced))
                    .keyboardType(.decimalPad)

                Text("miles")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(Theme.Spacing.md)
            .background(Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                    .strokeBorder(milesValidation.color.opacity(0.5), lineWidth: 1)
            }

            if milesValidation == .invalid {
                Text("Please enter a valid distance")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.highDemand)
            }
        }
        .animation(Theme.Animation.fast, value: milesValidation)
    }

    // MARK: - Date Section

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Trip Date")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)

            DatePicker(
                "Trip Date",
                selection: $tripDate,
                in: ...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .labelsHidden()
            .tint(.white)
            .padding(Theme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                    .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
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

    // MARK: - Vehicle Not Found Sheet

    private var vehicleNotFoundSheet: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.xl) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(Theme.Colors.highDemand.opacity(0.1))
                        .frame(width: 80, height: 80)

                    Image(systemName: "car.badge.questionmark")
                        .font(.system(size: 36))
                        .foregroundStyle(Theme.Colors.highDemand)
                }

                VStack(spacing: Theme.Spacing.sm) {
                    Text("Vehicle Not Found")
                        .font(Theme.Typography.title2)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("Plate \(plateNumber.uppercased()) isn't in our fleet yet. Would you like to submit it as a new vehicle spotting?")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Theme.Spacing.lg)
                }

                Spacer()

                VStack(spacing: Theme.Spacing.md) {
                    NavigationLink {
                        VehicleSpottingView()
                    } label: {
                        Text("Submit New Vehicle")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                    }

                    Button {
                        showSubmitVehiclePrompt = false
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xl)
            }
            .background(Theme.Colors.background)
            .navigationTitle("Vehicle Not Found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showSubmitVehiclePrompt = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationSizing(.form)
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
                Text("Trip Logged!")
                    .font(Theme.Typography.title2)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("Your trip has been submitted.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)

                if let m = miles {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "road.lanes")
                            .foregroundStyle(Theme.Colors.textSecondary)

                        Text("\(String(format: "%.1f", m)) miles recorded")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .padding(.top, Theme.Spacing.sm)
                }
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

    // MARK: - Helpers

    private func checkPlateDebounced() {
        plateCheckTask?.cancel()
        plateCheckResult = nil

        let cleaned = plateNumber.replacingOccurrences(of: " ", with: "").uppercased()
        guard !cleaned.isEmpty else {
            return
        }

        guard cleaned.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            return
        }

        isCheckingPlate = true

        plateCheckTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms debounce

            guard !Task.isCancelled else { return }

            do {
                let result = try await APIClient.shared.checkPlate(cleaned, provider: selectedProvider)
                await MainActor.run {
                    plateCheckResult = result
                    isCheckingPlate = false
                }
            } catch {
                await MainActor.run {
                    isCheckingPlate = false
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

    private func submitTrip() {
        guard let m = miles, let serviceArea = selectedServiceArea else { return }
        isSubmitting = true

        Task {
            do {
                var imageUrls: [String] = []
                for data in photoData {
                    let uploadResponse = try await APIClient.shared.uploadImage(data)
                    if let url = uploadResponse.url {
                        imageUrls.append(url)
                    }
                }

                let dateFormatter = ISO8601DateFormatter()
                dateFormatter.formatOptions = [.withFullDate]

                let request = TripReportRequest(
                    plateNumber: plateNumber.replacingOccurrences(of: " ", with: "").uppercased(),
                    provider: selectedProvider.rawValue,
                    miles: m,
                    tripDate: dateFormatter.string(from: tripDate),
                    serviceAreaId: serviceArea.id,
                    imageUrls: imageUrls.isEmpty ? nil : imageUrls
                )

                let response = try await APIClient.shared.submitTrip(request)

                await MainActor.run {
                    if response.success == true {
                        AppReviewService.trackPositiveContribution(weight: 2)
                        withAnimation(Theme.Animation.normal) {
                            showSuccess = true
                        }
                    } else {
                        errorMessage = response.error ?? "Failed to submit trip"
                    }
                    isSubmitting = false
                }
            } catch APIError.unauthorized {
                await MainActor.run {
                    errorMessage = "Please sign in to log a trip"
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
        TripLoggingView()
    }
    .environment(AuthService.shared)
    .preferredColorScheme(.dark)
}
