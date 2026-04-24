//
//  SettingsView.swift
//  Robotaxi Tracker
//

import SwiftUI
import SafariServices

struct SettingsView: View {
    @Environment(AuthService.self) private var authService
    @State private var showingSignIn = false
    @State private var showingProfile = false
    @State private var showingSignOutConfirmation = false
    @State private var showingDeleteAccountConfirmation = false
    @State private var showingFinalDeleteConfirmation = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var webViewURL: URL?
    @State private var showingTeslaDisconnectConfirmation = false
    @State private var showingTeslaSyncSetup = false

    // Settings state
    @State private var distanceUnit: DistanceUnit = .miles
    @State private var profileVisible: Bool = true
    @State private var avatarSource: AvatarSource = .auth
    @State private var displayName: String = ""
    @State private var bio: String = ""
    @State private var hapticsEnabled: Bool = LocalPreferences.hapticsEnabled()
    @State private var defaultProvider: VehicleProvider = LocalPreferences.defaultProvider()
    @State private var defaultCitySlug: String = ""
    @State private var defaultServiceAreas: [ServiceArea] = []
    @State private var isLoadingDefaultServiceAreas = false
    @State private var teslaConnected = false
    @State private var teslaAutoSyncEnabled = LocalPreferences.teslaAutoSyncEnabled()
    @State private var teslaLastSyncDate = LocalPreferences.teslaLastSyncDate()
    @State private var isTeslaSyncing = false
    @State private var teslaSyncMessage: String?
    @State private var teslaSyncError: String?

    // Original values from API (for change detection)
    @State private var originalDistanceUnit: DistanceUnit = .miles
    @State private var originalProfileVisible: Bool = true
    @State private var originalAvatarSource: AvatarSource = .auth
    @State private var originalDisplayName: String = ""
    @State private var originalBio: String = ""

    // Edit state
    @State private var isEditing = false
    @State private var isSaving = false
    @State private var showSaveSuccess = false
    @State private var saveError: String?
    @State private var isLoadingSettings = false
    @State private var hasLoadedInitialSettings = false
    @State private var showingBioEditor = false

    private var user: User? {
        authService.currentUser
    }

    private var isSignedIn: Bool {
        authService.isAuthenticated
    }

    private var defaultCityOptions: [ServiceArea] {
        defaultServiceAreas.filter { $0.provider == defaultProvider }
    }

    private var saveErrorIsPresented: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )
    }

    private var deleteAccountErrorIsPresented: Binding<Bool> {
        Binding(
            get: { deleteAccountError != nil },
            set: { if !$0 { deleteAccountError = nil } }
        )
    }

    private var teslaSyncMessageIsPresented: Binding<Bool> {
        Binding(
            get: { teslaSyncMessage != nil },
            set: { if !$0 { teslaSyncMessage = nil } }
        )
    }

    private var teslaSyncErrorIsPresented: Binding<Bool> {
        Binding(
            get: { teslaSyncError != nil },
            set: { if !$0 { teslaSyncError = nil } }
        )
    }

    private var settingsBackground: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [
                    Theme.Colors.textSecondary.opacity(0.06),
                    Color.clear
                ],
                center: .top,
                startRadius: 0,
                endRadius: 500
            )
            .ignoresSafeArea()
        }
    }

    var body: some View {
        NavigationStack {
            settingsList
        }
        .sheet(isPresented: $showingSignIn) {
            SignInView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingBioEditor) {
            BioEditorView(bio: $bio)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingTeslaSyncSetup, onDismiss: {
            Task {
                await refreshTeslaIntegrationState()
            }
        }) {
            TeslaImportView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $webViewURL) { url in
            SafariView(url: url)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .alert(
            "Sign Out",
            isPresented: $showingSignOutConfirmation
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Sign Out", role: .destructive) {
                Haptics.warning()
                signOut()
            }
        } message: {
            Text("Are you sure you want to sign out?")
        }
        .alert("Saved", isPresented: $showSaveSuccess) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Your settings have been saved.")
        }
        .alert("Error", isPresented: saveErrorIsPresented) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(saveError ?? "Failed to save settings")
        }
        .alert(
            "Delete Account?",
            isPresented: $showingDeleteAccountConfirmation
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Continue", role: .destructive) {
                Haptics.warning()
                showingFinalDeleteConfirmation = true
            }
        } message: {
            Text("This will permanently delete your account and all your data including trips, spottings, and contributions. This action cannot be undone.")
        }
        .alert(
            "Are you absolutely sure?",
            isPresented: $showingFinalDeleteConfirmation
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Delete My Account", role: .destructive) {
                Haptics.warning()
                deleteAccount()
            }
        } message: {
            Text("Your account and all associated data will be permanently deleted. This cannot be reversed.")
        }
        .alert("Error", isPresented: deleteAccountErrorIsPresented) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(deleteAccountError ?? "Failed to delete account")
        }
        .alert(
            "Disconnect Tesla Account?",
            isPresented: $showingTeslaDisconnectConfirmation
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Disconnect", role: .destructive) {
                Haptics.warning()
                disconnectTeslaAccount()
            }
        } message: {
            Text("This removes Tesla credentials from Keychain and stops Tesla ride syncing until you reconnect.")
        }
        .alert("Tesla Sync", isPresented: teslaSyncMessageIsPresented) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(teslaSyncMessage ?? "")
        }
        .alert("Tesla Sync Error", isPresented: teslaSyncErrorIsPresented) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(teslaSyncError ?? "Failed to sync Tesla rides")
        }
        .task {
            await fetchSettingsFromConvex()
            await loadDefaultServiceAreas()
            applyDefaultCitySelection()
            await refreshTeslaIntegrationState()
        }
        .onChange(of: user?.id) { oldId, newId in
            // Only refetch if user actually changed (sign in/out)
            if oldId != newId {
                hasLoadedInitialSettings = false
                Task {
                    await fetchSettingsFromConvex()
                    await refreshTeslaIntegrationState()
                }
            }
        }
        .onChange(of: defaultProvider) { _, newProvider in
            Haptics.selection()
            LocalPreferences.setDefaultProvider(newProvider)
            applyDefaultCitySelection(for: newProvider)
        }
        .onChange(of: defaultCitySlug) { _, newSlug in
            Haptics.selection()
            LocalPreferences.setDefaultServiceAreaSlug(newSlug.isEmpty ? nil : newSlug, for: defaultProvider)
        }
        .onChange(of: hapticsEnabled) { _, isEnabled in
            LocalPreferences.setHapticsEnabled(isEnabled)
            if isEnabled {
                Haptics.selection()
            }
        }
        .onChange(of: teslaAutoSyncEnabled) { _, isEnabled in
            LocalPreferences.setTeslaAutoSyncEnabled(isEnabled)
            Task {
                await TeslaAutoSyncService.shared.handleAutoSyncPreferenceChanged(isEnabled: isEnabled)
            }
        }
    }

    private var settingsList: some View {
        List {
            headerSection
            profileSection
            profileSettingsSection
            rideStatsSection
            preferencesSection
            teslaSyncSection
            aboutSection
            debugSection
            accountActionsSection
        }
        .listSectionSpacing(Theme.Spacing.md)
        .contentMargins(.top, Theme.Spacing.xs, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(settingsBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                EmptyView()
            }
        }
        .listStyle(.insetGrouped)
        .navigationDestination(isPresented: $showingProfile) {
            if let username = user?.username {
                ProfileView(username: username)
            }
        }
    }

    // MARK: - View Sections

    @ViewBuilder
    private var headerSection: some View {
        Section {
            ProfileHeaderView()
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listSectionSpacing(0)
    }

    @ViewBuilder
    private var profileSection: some View {
        Section {
            if let user = user {
                ProfileRow(user: user)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if user.username != nil {
                            Haptics.selection()
                            showingProfile = true
                        }
                    }
            } else {
                SignInPrompt(onSignIn: { showingSignIn = true })
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var profileSettingsSection: some View {
        if let user = user {
            Section("Profile Settings") {
                Picker("Show Avatar", selection: $avatarSource) {
                    Text("From \(user.authProvider?.rawValue.capitalized ?? "Provider")").tag(AvatarSource.auth)
                    Text("No Avatar").tag(AvatarSource.none)
                }

                if user.canEditDisplayName {
                    HStack {
                        Text("Display Name")
                        Spacer()
                        TextField("Display Name", text: $displayName)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                } else {
                    HStack {
                        Text("Display Name")
                        Spacer()
                        Text(user.displayName ?? "Not set")
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }

                Button {
                    Haptics.selection()
                    showingBioEditor = true
                } label: {
                    HStack {
                        Text("About")
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Spacer()
                        if bio.isEmpty {
                            Text("Add bio")
                                .foregroundStyle(Theme.Colors.textMuted)
                        } else {
                            Text(bio)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .lineLimit(1)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
            }
            .listRowBackground(Color.white.opacity(0.04))
        }
    }

    @ViewBuilder
    private var rideStatsSection: some View {
        Section("Ride Stats") {
            if isSignedIn {
                NavigationLink {
                    RideStatsView()
                } label: {
                    HStack(spacing: Theme.Spacing.md) {
                        Image(systemName: "chart.bar.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("View Ride Stats")
                                .foregroundStyle(Theme.Colors.textPrimary)
                            Text("Totals, vehicles, and monthly history")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.Colors.textMuted)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("Sign in to view ride stats")
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("Track your total trips, distance, and history")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.vertical, 2)
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var preferencesSection: some View {
        Section("Preferences") {
            Picker("Distance Unit", selection: $distanceUnit) {
                ForEach(DistanceUnit.allCases, id: \.self) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }

            Toggle("Haptics", isOn: $hapticsEnabled)
                .tint(Theme.Colors.available)

            Picker("Default Provider", selection: $defaultProvider) {
                ForEach(VehicleProvider.allCases) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }

            if isLoadingDefaultServiceAreas {
                HStack {
                    Text("Default City")
                    Spacer()
                    ProgressView()
                        .tint(Theme.Colors.textMuted)
                }
            } else if defaultCityOptions.isEmpty {
                HStack {
                    Text("Default City")
                    Spacer()
                    Text("No cities available")
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            } else {
                Picker("Default City", selection: $defaultCitySlug) {
                    ForEach(defaultCityOptions, id: \.slug) { area in
                        Text(area.name).tag(area.slug)
                    }
                }
            }

            if user != nil {
                Toggle("Public Profile", isOn: $profileVisible)
                    .tint(Theme.Colors.available)

                if !profileVisible {
                    Text("Your profile and contributions will be hidden from other users")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }

            if hasUnsavedChanges && isSignedIn {
                Button {
                    Haptics.impact(.light)
                    saveSettings()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving {
                            ProgressView()
                                .tint(.black)
                        } else {
                            Text("Save Changes")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                    .foregroundStyle(.black)
                }
                .listRowBackground(
                    Color.white
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.small))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                )
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var teslaSyncSection: some View {
        Section {
            if !isSignedIn {
                // Signed-out state
                HStack(spacing: Theme.Spacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                            .fill(Theme.Colors.teslaRed.opacity(0.12))
                            .frame(width: 36, height: 36)

                        TeslaLogo(size: 16, color: Theme.Colors.teslaRed)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tesla Ride Sync")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Text("Sign in to auto-import rides")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    Haptics.selection()
                    showingSignIn = true
                }
            } else {
                // Connection status
                HStack(spacing: Theme.Spacing.md) {
                    ZStack {
                        Circle()
                            .fill(teslaConnected ? Theme.Colors.available.opacity(0.15) : Theme.Colors.teslaRed.opacity(0.1))
                            .frame(width: 32, height: 32)

                        if teslaConnected {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.Colors.available)
                        } else {
                            TeslaLogo(size: 14, color: Theme.Colors.textMuted)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tesla Account")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Text(teslaConnected ? "Connected" : "Not connected")
                            .font(.system(size: 13))
                            .foregroundStyle(teslaConnected ? Theme.Colors.available : Theme.Colors.textMuted)
                    }

                    Spacer()

                    if !teslaConnected {
                        Button {
                            Haptics.selection()
                            showingTeslaSyncSetup = true
                        } label: {
                            Text("Set Up")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, Theme.Spacing.md)
                                .padding(.vertical, Theme.Spacing.sm)
                                .background(Color.white)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if teslaConnected {
                    Toggle("Automatic Ride Sync", isOn: $teslaAutoSyncEnabled)
                        .tint(Theme.Colors.available)

                    if let lastSync = teslaLastSyncDate {
                        HStack {
                            Text("Last Synced")
                                .foregroundStyle(Theme.Colors.textPrimary)
                            Spacer()
                            Text(lastSync.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }

                    // Sync Now button
                    Button {
                        Haptics.selection()
                        syncTeslaNow()
                    } label: {
                        HStack {
                            Spacer()
                            if isTeslaSyncing {
                                ProgressView()
                                    .tint(.black)
                            } else {
                                HStack(spacing: Theme.Spacing.sm) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("Sync Now")
                                        .fontWeight(.semibold)
                                }
                            }
                            Spacer()
                        }
                        .foregroundStyle(.black)
                    }
                    .listRowBackground(
                        Color.white
                            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.small))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                    )
                    .disabled(isTeslaSyncing)

                    // Disconnect
                    Button(role: .destructive) {
                        Haptics.warning()
                        showingTeslaDisconnectConfirmation = true
                    } label: {
                        HStack {
                            Spacer()
                            Text("Disconnect Tesla Account")
                                .font(.system(size: 15))
                            Spacer()
                        }
                    }
                }
            }
        } header: {
            HStack(spacing: Theme.Spacing.sm) {
                Text("Tesla Sync")
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var aboutSection: some View {
        Section("About") {
            Button {
                Haptics.selection()
                webViewURL = URL(string: "\(AppConfig.apiURL)/methodology")
            } label: {
                Label("Methodology", systemImage: "chart.bar.doc.horizontal")
            }

            Button {
                Haptics.selection()
                webViewURL = URL(string: "\(AppConfig.apiURL)/privacy")
            } label: {
                Label("Privacy Policy", systemImage: "hand.raised")
            }

            Button {
                Haptics.selection()
                webViewURL = URL(string: "\(AppConfig.apiURL)/terms")
            } label: {
                Label("Terms of Service", systemImage: "doc.text")
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var debugSection: some View {
        Section("Debug") {
            HStack {
                Text("Version")
                Spacer()
                Text(Bundle.main.appVersion)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            HStack {
                Text("Build")
                Spacer()
                Text(Bundle.main.buildNumber)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .listRowBackground(Color.white.opacity(0.04))
    }

    @ViewBuilder
    private var accountActionsSection: some View {
        if isSignedIn {
            Section {
                Button(role: .destructive) {
                    Haptics.selection()
                    showingSignOutConfirmation = true
                } label: {
                    HStack {
                        Spacer()
                        if authService.isLoading && !isDeletingAccount {
                            ProgressView()
                                .tint(.red)
                        } else {
                            Text("Sign Out")
                        }
                        Spacer()
                    }
                }
                .disabled(authService.isLoading || isDeletingAccount)
            }
            .listRowBackground(Color.white.opacity(0.04))

            Section {
                Button(role: .destructive) {
                    Haptics.selection()
                    showingDeleteAccountConfirmation = true
                } label: {
                    HStack {
                        Spacer()
                        if isDeletingAccount {
                            ProgressView()
                                .tint(.red)
                        } else {
                            Text("Delete Account")
                        }
                        Spacer()
                    }
                }
                .disabled(authService.isLoading || isDeletingAccount)
            }
            .listRowBackground(Color.white.opacity(0.04))
        }
    }

    // MARK: - Computed Properties

    private var hasUnsavedChanges: Bool {
        guard user != nil else { return false }

        return distanceUnit != originalDistanceUnit ||
               profileVisible != originalProfileVisible ||
               avatarSource != originalAvatarSource ||
               displayName != originalDisplayName ||
               bio != originalBio
    }

    // MARK: - Actions

    private func loadUserSettings() {
        guard let user = user else { return }

        distanceUnit = user.distanceUnits ?? .miles
        profileVisible = user.profileVisible ?? true
        avatarSource = user.avatarSource ?? .auth
        displayName = user.displayName ?? ""
        bio = user.bio ?? ""
    }

    /// Fetch settings directly from Convex to get the latest values
    private func fetchSettingsFromConvex(force: Bool = false) async {
        // Skip if already loaded (unless forced)
        guard !hasLoadedInitialSettings || force else { return }

        guard isSignedIn, let userId = user?.id else {
            loadUserSettings()
            hasLoadedInitialSettings = true
            return
        }

        isLoadingSettings = true

        do {
            // Fetch directly from Convex (public read access)
            let settings = try await ConvexUserService.shared.fetchUserSettings(userId: userId)

            await MainActor.run {
                // Set current values
                distanceUnit = settings.distanceUnits ?? .miles
                profileVisible = settings.profileVisible
                avatarSource = settings.avatarSource
                displayName = settings.displayName ?? ""
                bio = settings.bio ?? ""

                // Store original values for change detection
                originalDistanceUnit = distanceUnit
                originalProfileVisible = profileVisible
                originalAvatarSource = avatarSource
                originalDisplayName = displayName
                originalBio = bio

                isLoadingSettings = false
                hasLoadedInitialSettings = true
            }
        } catch {
            print("[SettingsView] Failed to fetch from Convex: \(error)")
            // Fall back to local user data if Convex fails
            await MainActor.run {
                loadUserSettings()
                isLoadingSettings = false
                hasLoadedInitialSettings = true
            }
        }
    }

    private func loadDefaultServiceAreas() async {
        guard defaultServiceAreas.isEmpty else { return }
        isLoadingDefaultServiceAreas = true
        do {
            let areas = try await ConvexService.shared.fetchServiceAreas()
            await MainActor.run {
                defaultServiceAreas = areas
                isLoadingDefaultServiceAreas = false
            }
        } catch {
            print("[SettingsView] Failed to load service areas for defaults: \(error)")
            await MainActor.run {
                isLoadingDefaultServiceAreas = false
            }
        }
    }

    private func applyDefaultCitySelection(for provider: VehicleProvider? = nil) {
        let provider = provider ?? defaultProvider
        let options = defaultServiceAreas.filter { $0.provider == provider }
        if let stored = LocalPreferences.defaultServiceAreaSlug(for: provider),
           options.contains(where: { $0.slug == stored }) {
            defaultCitySlug = stored
        } else if let first = options.first {
            defaultCitySlug = first.slug
            LocalPreferences.setDefaultServiceAreaSlug(first.slug, for: provider)
        } else {
            defaultCitySlug = ""
            LocalPreferences.setDefaultServiceAreaSlug(nil, for: provider)
        }
    }

    private func refreshTeslaIntegrationState() async {
        let connected = await TeslaAuthService.shared.hasStoredCredentials()

        await MainActor.run {
            teslaConnected = connected
            teslaAutoSyncEnabled = LocalPreferences.teslaAutoSyncEnabled()
            teslaLastSyncDate = LocalPreferences.teslaLastSyncDate()
        }
    }

    private func syncTeslaNow() {
        isTeslaSyncing = true
        teslaSyncError = nil

        Task {
            let outcome = await TeslaAutoSyncService.shared.triggerManualSync()

            await MainActor.run {
                isTeslaSyncing = false
                teslaLastSyncDate = LocalPreferences.teslaLastSyncDate()

                switch outcome {
                case .synced(let imported, let skipped):
                    teslaSyncMessage = "Imported \(imported) new rides (\(skipped) already imported)."
                case .noRides:
                    teslaSyncMessage = "No Tesla rides found to sync."
                case .skipped(let reason):
                    teslaSyncMessage = reason
                case .failed(let message):
                    teslaSyncError = message
                }
            }
        }
    }

    private func disconnectTeslaAccount() {
        Task {
            await TeslaAuthService.shared.clearTokens()
            LocalPreferences.setTeslaLastSyncDate(nil)
            await refreshTeslaIntegrationState()

            await MainActor.run {
                teslaSyncMessage = "Tesla account disconnected."
            }
        }
    }

    private func saveSettings() {
        isSaving = true

        Task {
            do {
                let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)

                var updates = UserSettingsUpdate()
                updates.distanceUnits = distanceUnit
                updates.profileVisible = profileVisible
                updates.avatarSource = avatarSource
                updates.bio = trimmedBio.isEmpty ? nil : trimmedBio

                if user?.canEditDisplayName == true {
                    updates.displayName = trimmedDisplayName.isEmpty ? nil : trimmedDisplayName
                }

                _ = try await authService.updateSettings(updates)

                displayName = trimmedDisplayName
                bio = trimmedBio

                // Update original values to reflect saved state
                originalDistanceUnit = distanceUnit
                originalProfileVisible = profileVisible
                originalAvatarSource = avatarSource
                originalDisplayName = displayName
                originalBio = bio

                Haptics.success()
                showSaveSuccess = true
            } catch {
                Haptics.error()
                saveError = error.localizedDescription
            }
            isSaving = false
        }
    }

    private func signOut() {
        Task {
            try? await authService.signOut()
        }
    }

    private func deleteAccount() {
        isDeletingAccount = true
        Task {
            do {
                try await authService.deleteAccount()
            } catch {
                Haptics.error()
                deleteAccountError = error.localizedDescription
            }
            isDeletingAccount = false
        }
    }

}

// MARK: - Profile Row

struct ProfileRow: View {
    let user: User

    private var shareURL: URL? {
        guard let username = user.username else { return nil }
        return URL(string: "\(AppConfig.apiURL)/u/\(username)")
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Avatar
            AvatarView(user: user, size: 60)

            // Info
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                HStack(spacing: Theme.Spacing.sm) {
                    Text(user.displayNameOrUsername)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    if user.isAdmin {
                        Text("Admin")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                            }
                    }
                }

                if let username = user.username {
                    Text("@\(username)")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding(.vertical, Theme.Spacing.sm)
        .contextMenu {
            if let username = user.username {
                Button {
                    UIPasteboard.general.string = "@\(username)"
                    Haptics.selection()
                } label: {
                    Label("Copy Username", systemImage: "at")
                }
            }

            Button {
                UIPasteboard.general.string = user.displayNameOrUsername
                Haptics.selection()
            } label: {
                Label("Copy Display Name", systemImage: "doc.on.doc")
            }

            Divider()

            if let shareURL = shareURL {
                ShareLink(item: shareURL) {
                    Label("Share Profile", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

// MARK: - Sign In Prompt

struct SignInPrompt: View {
    let onSignIn: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "person.circle")
                .font(.system(size: 50))
                .foregroundStyle(Theme.Colors.textSecondary)

            Text("Sign in to track your contributions")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                Haptics.selection()
                onSignIn()
            } label: {
                Text("Sign In")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
        }
        .padding(.vertical)
    }
}

// MARK: - About View

struct AboutView: View {
    private let greyGradient = LinearGradient(
        colors: [Color.white, Color(hex: "a1a1aa")],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                // App Icon
                Image(systemName: "car.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(greyGradient)
                    .padding(.top, Theme.Spacing.xxxl)

                Text("Robotaxi Tracker")
                    .font(Theme.Typography.title)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("Track the autonomous vehicle revolution")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)

                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    Text("About")
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("Robotaxi Tracker is a community-driven platform for tracking autonomous vehicles from Tesla, Waymo, and other providers. Our mission is to document and share the progress of self-driving technology.")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .padding()
                .liquidGlass()
                .padding(.horizontal)

                Spacer()
            }
        }
        .background {
            ZStack {
                Color.black.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.textSecondary.opacity(0.06),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

// MARK: - Bundle Extension

extension Bundle {
    var appVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var buildNumber: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}

// MARK: - Safari View

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        return SFSafariViewController(url: url, configuration: config)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

// MARK: - Bio Editor View

struct BioEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var bio: String
    @State private var editedBio: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                Text("Tell others about yourself")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.horizontal)

                TextEditor(text: $editedBio)
                    .focused($isFocused)
                    .scrollContentBackground(.hidden)
                    .padding(Theme.Spacing.sm)
                    .background(Theme.Colors.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                    .padding(.horizontal)

                Spacer()
            }
            .padding(.top)
            .background(Color.black)
            .navigationTitle("Edit Bio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Haptics.selection()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Haptics.impact(.light)
                        bio = editedBio
                        Haptics.success()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                editedBio = bio
                isFocused = true
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - URL Identifiable

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

#Preview {
    SettingsView()
        .environment(AuthService.shared)
}
