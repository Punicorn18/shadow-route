import SwiftUI
import MapKit

struct HomeView: View {
    @Environment(RouteSearchViewModel.self) private var viewModel
    @Environment(LocationService.self) private var locationService

    @State private var originText = ""
    @State private var destinationText = ""
    @State private var showSearchPanel = true
    @State private var lastLocationLatitude: Double?
    @State private var showDatePicker = false
    @State private var showLayersSheet = false

    private var hasRoutes: Bool { !viewModel.routes.isEmpty }

    var body: some View {
        ZStack(alignment: .top) {
            // Full-screen map (always visible)
            RouteMapView()
                .ignoresSafeArea()

            // Foreground content: search card + optional banner, then routes
            VStack(spacing: 0) {
                searchCard
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                if let error = viewModel.coolMapDataError {
                    coolMapErrorBanner(error)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }

                Spacer()

                // Bottom area: route cards or loading; no panel shown idle
                if viewModel.isLoading {
                    loadingPill
                        .padding(.bottom, 40)
                } else if hasRoutes {
                    RouteBottomSheet()
                }
            }

            // Floating Layers button (info / refresh / detail)
            VStack {
                HStack {
                    Spacer()
                    layersButton
                        .padding(.trailing, 16)
                }
                .padding(.top, 200)
                Spacer()
            }
        }
        .onAppear {
            locationService.requestPermission()
            locationService.requestLocation()
            Task { await viewModel.refreshConstructionSites() }
            // Stale-while-revalidate: hydrate the Cool Map layers from disk
            // first so the user sees pins instantly, then race the live
            // refresh in the background and overwrite.
            Task {
                await viewModel.hydrateCoolMapMarkersFromCache()
                await viewModel.refreshCoolMapMarkers()
            }
        }
        .onChange(of: locationService.currentLocation?.latitude) { _, lat in
            guard let lat, lastLocationLatitude == nil else { return }
            lastLocationLatitude = lat
            if viewModel.origin == nil, let loc = locationService.currentLocation {
                viewModel.origin = loc
                viewModel.ensureBridge()
            }
        }
        .sheet(isPresented: $showDatePicker) {
            datePickerSheet
        }
        .sheet(isPresented: $showLayersSheet) {
            MapLayersSheet()
                .environment(viewModel)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Search card (matches reference: white rounded card with chevron)

    private var searchCard: some View {
        @Bindable var vm = viewModel

        return VStack(spacing: 0) {
            // Origin row
            HStack(spacing: 12) {
                Circle()
                    .stroke(TaipeiTheme.brand, lineWidth: 2)
                    .frame(width: 12, height: 12)

                SearchBarView(
                    placeholder: L10n.originPlaceholder,
                    text: $originText,
                    onSelect: { mapItem in
                        viewModel.origin = mapItem.location.coordinate
                        viewModel.originName = mapItem.name ?? "Selected"
                    }
                )

                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TaipeiTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

            // Connecting dotted vertical line
            HStack(spacing: 12) {
                VStack(spacing: 3) {
                    ForEach(0..<3) { _ in
                        Circle()
                            .fill(TaipeiTheme.divider)
                            .frame(width: 3, height: 3)
                    }
                }
                .frame(width: 12, alignment: .center)
                Spacer()
            }
            .padding(.horizontal, 14)

            // Destination row
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(TaipeiTheme.brand)
                    .frame(width: 12, height: 12)

                SearchBarView(
                    placeholder: L10n.destinationPlaceholder,
                    text: $destinationText,
                    onSelect: { mapItem in
                        viewModel.destination = mapItem
                    }
                )

                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TaipeiTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 12)

            Divider()
                .background(TaipeiTheme.divider)

            // Action row
            HStack(spacing: 8) {
                dateChip
                sunChip

                Spacer()

                goButton
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(TaipeiTheme.Typography.body)
                    .foregroundStyle(TaipeiTheme.error)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(TaipeiTheme.surface)
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        )
    }

    private var dateChip: some View {
        Button { showDatePicker = true } label: {
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 10, weight: .semibold))
                Text(formattedDate)
                    .font(TaipeiTheme.Typography.caption)
            }
            .foregroundStyle(TaipeiTheme.brandDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(TaipeiTheme.brandTint, in: Capsule())
        }
    }

    private var sunChip: some View {
        HStack(spacing: 4) {
            Image(systemName: viewModel.sunAltitude > 0 ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(viewModel.sunAltitude > 0 ? TaipeiTheme.secondary : TaipeiTheme.night)
            Text(localizedSunText)
                .font(TaipeiTheme.Typography.caption)
                .foregroundStyle(TaipeiTheme.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(TaipeiTheme.surfaceSecondary, in: Capsule())
    }

    private var goButton: some View {
        Button {
            Task {
                showSearchPanel = false
                await viewModel.findRoutes()
            }
        } label: {
            HStack(spacing: 6) {
                Text(L10n.goButton)
                    .font(TaipeiTheme.Typography.h3)
                Text(L10n.goSubtitle)
                    .font(.system(size: 10, weight: .semibold))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                LinearGradient(
                    colors: [TaipeiTheme.brand, TaipeiTheme.brandDark],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Capsule()
            )
            .shadow(color: TaipeiTheme.brand.opacity(0.35), radius: 6, y: 3)
        }
        .disabled(viewModel.isLoading || viewModel.destination == nil)
        .opacity(viewModel.destination == nil ? 0.45 : 1)
    }

    private var loadingPill: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(TaipeiTheme.brand)
            Text(L10n.loadingRoutes)
                .font(TaipeiTheme.Typography.h3)
                .foregroundStyle(TaipeiTheme.textPrimary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
    }

    // MARK: - Map layers control (floating button + error banner)

    private func coolMapErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(TaipeiTheme.secondary)
            Text(message)
                .font(TaipeiTheme.Typography.body)
                .foregroundStyle(TaipeiTheme.textPrimary)
                .lineLimit(2)
            Spacer()
            Button {
                Task { await viewModel.refreshCoolMapMarkers() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(TaipeiTheme.brand)
            }
            .disabled(viewModel.isLoadingCoolMapMarkers)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(TaipeiTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
    }

    private var layersButton: some View {
        Button {
            showLayersSheet = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "square.3.stack.3d")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(TaipeiTheme.brand)
                    .frame(width: 46, height: 46)
                    .background(TaipeiTheme.surface, in: Circle())
                    .overlay(
                        Circle().stroke(TaipeiTheme.brandTint, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)

                if viewModel.isLoadingCoolMapMarkers || viewModel.isLoadingConstructionSites {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(TaipeiTheme.brand)
                        .padding(4)
                        .background(Circle().fill(TaipeiTheme.surface))
                        .offset(x: 4, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Formatting helpers

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.dateFormat = Calendar.current.isDateInToday(viewModel.selectedDate)
            ? "'\(L10n.todayPrefix) 'a h:mm"
            : "M/d a h:mm"
        return formatter.string(from: viewModel.selectedDate)
    }

    private var localizedSunText: String {
        guard viewModel.sunAltitude > 0 else { return L10n.sunBelowHorizon }

        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((viewModel.sunAzimuth + 22.5).truncatingRemainder(dividingBy: 360) / 45)
        let englishDir = directions[index % 8]
        return L10n.sunDirection(chineseDirection(for: englishDir), Int(viewModel.sunAltitude))
    }

    private var datePickerSheet: some View {
        @Bindable var vm = viewModel

        return NavigationStack {
            VStack {
                DatePicker(
                    L10n.datePickerLabel,
                    selection: $vm.selectedDate,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
                .tint(TaipeiTheme.brand)
                .padding()
                Spacer()
            }
            .navigationTitle(L10n.datePickerTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.done) { showDatePicker = false }
                        .foregroundStyle(TaipeiTheme.brand)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Map layers sheet (TaipeiPASS style)

/// Detailed layer panel — accessible from the top app bar's right icon.
struct MapLayersSheet: View {
    @Environment(RouteSearchViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(MapMarkerKind.allCases) { kind in
                        MapLayerToggleRow(kind: kind)
                    }
                } header: {
                    Text(L10n.layersSheetSection)
                        .font(TaipeiTheme.Typography.caption)
                        .foregroundStyle(TaipeiTheme.textSecondary)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let error = viewModel.coolMapDataError {
                            Text(error)
                                .font(TaipeiTheme.Typography.body)
                                .foregroundStyle(TaipeiTheme.error)
                        } else {
                            Text(L10n.layersFooter)
                                .font(TaipeiTheme.Typography.body)
                                .foregroundStyle(TaipeiTheme.textSecondary)
                        }
                        Text(coolMapLastUpdatedLabel)
                            .font(TaipeiTheme.Typography.caption)
                            .foregroundStyle(TaipeiTheme.textSecondary)
                    }
                }

                Section {
                    Button {
                        Task {
                            await viewModel.refreshConstructionSites()
                            await viewModel.refreshCoolMapMarkers()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLoadingCoolMapMarkers || viewModel.isLoadingConstructionSites {
                                ProgressView().controlSize(.mini)
                                Text(L10n.refreshing)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                Text(L10n.refreshAll)
                            }
                            Spacer()
                        }
                        .foregroundStyle(TaipeiTheme.brand)
                        .font(TaipeiTheme.Typography.h3)
                    }
                    .disabled(viewModel.isLoadingCoolMapMarkers || viewModel.isLoadingConstructionSites)
                }
            }
            .navigationTitle(L10n.layersTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.done) { dismiss() }
                        .foregroundStyle(TaipeiTheme.brand)
                }
            }
        }
    }

    /// Localized "Last updated: X ago" string for the Cool Map layers.
    /// Uses `RelativeDateTimeFormatter` for natural Chinese phrasing
    /// (e.g. "5 分鐘前", "2 小時前", "昨天").
    private var coolMapLastUpdatedLabel: String {
        guard let date = viewModel.coolMapLastUpdated else {
            return L10n.coolMapLastUpdatedNever
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_TW")
        formatter.unitsStyle = .full
        return L10n.coolMapLastUpdated(formatter.localizedString(for: date, relativeTo: Date()))
    }
}

private struct MapLayerToggleRow: View {
    @Environment(RouteSearchViewModel.self) private var viewModel
    let kind: MapMarkerKind

    var body: some View {
        let isOn = Binding<Bool>(
            get: { viewModel.visibleMarkerKinds.contains(kind) },
            set: { viewModel.toggleKind(kind, isOn: $0) }
        )

        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color(kind.tintColor))
                        .frame(width: 36, height: 36)
                    Image(systemName: kind.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(kind.glyphTintColor))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.displayName)
                        .font(TaipeiTheme.Typography.h3)
                        .foregroundStyle(TaipeiTheme.textPrimary)
                    Text(kind.subtitleName)
                        .font(TaipeiTheme.Typography.body)
                        .foregroundStyle(TaipeiTheme.textSecondary)
                    Text(countLabel)
                        .font(TaipeiTheme.Typography.caption)
                        .foregroundStyle(TaipeiTheme.brandDark)
                }
            }
        }
        .tint(TaipeiTheme.brand)
    }

    private var countLabel: String {
        let count = viewModel.markerCount(for: kind)
        if count == 0 { return L10n.noPointsLoaded }
        return L10n.pointsOnMap(count) + " 個點位"
    }
}
