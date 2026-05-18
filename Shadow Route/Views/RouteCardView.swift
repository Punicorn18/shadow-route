import SwiftUI
import UIKit
import MapKit

struct RouteCardView: View {
    let route: ShadedRoute
    let rank: Int
    let isShadiest: Bool
    let isSelected: Bool
    let onTap: () -> Void

    /// Three-stop palette anchored on the TaipeiPASS primary teal so high
    /// shade reads as the brand color, medium as caution amber, low as
    /// error red — same color hierarchy the style guide proposes for
    /// status messaging.
    private var badgeColor: Color {
        switch route.shadePercentage {
        case 70...100: return TaipeiTheme.brand
        case 40..<70:  return TaipeiTheme.secondary
        default:       return TaipeiTheme.error
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                // Shade ring
                ZStack {
                    Circle()
                        .stroke(badgeColor.opacity(0.18), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: route.shadeScore)
                        .stroke(badgeColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(badgeColor)
                        Text("\(route.shadePercentage)%")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(badgeColor)
                    }
                }
                .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(route.formattedWalkTime)
                            .font(TaipeiTheme.Typography.h3)
                            .foregroundStyle(TaipeiTheme.textPrimary)
                        Text("·")
                            .foregroundStyle(TaipeiTheme.textSecondary)
                        Text(route.formattedDistance)
                            .font(TaipeiTheme.Typography.body)
                            .foregroundStyle(TaipeiTheme.textSecondary)
                    }

                    HStack(spacing: 6) {
                        if isShadiest {
                            Label(L10n.shadiestBadge, systemImage: "crown.fill")
                                .font(TaipeiTheme.Typography.caption)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badgeColor, in: Capsule())
                        }

                        Text(L10n.routeRank(rank))
                            .font(TaipeiTheme.Typography.caption)
                            .foregroundStyle(TaipeiTheme.textSecondary)
                    }
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(TaipeiTheme.brand)
                        .font(.title3)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? TaipeiTheme.brandTint : TaipeiTheme.surfaceSecondary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? TaipeiTheme.brand.opacity(0.45) : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

struct RouteBottomSheet: View {
    @Environment(RouteSearchViewModel.self) private var viewModel

    /// Two-position sheet detents. The sheet is anchored to the bottom of the
    /// screen with a fixed height of `expandedHeight`; "collapsing" simply
    /// translates the sheet downward by `collapseTravel`, leaving a 92 pt peek
    /// of the handle + title row visible so the user can see the map beneath.
    private enum Detent { case expanded, collapsed }
    @State private var detent: Detent = .expanded
    @GestureState private var dragTranslation: CGFloat = 0

    private static let expandedHeight: CGFloat = 460
    private static let collapsedHeight: CGFloat = 92
    private static let collapseTravel: CGFloat = expandedHeight - collapsedHeight

    /// Distance the sheet is currently translated *downward* from its expanded
    /// resting position. 0 = fully expanded, `collapseTravel` = fully
    /// collapsed (only the handle + title peek visible).
    private var hideAmount: CGFloat {
        let base: CGFloat = (detent == .collapsed) ? Self.collapseTravel : 0
        let live = base + dragTranslation
        return max(0, min(live, Self.collapseTravel))
    }

    /// Drag gesture installed on the handle and the title row (but *not* the
    /// route ScrollView, so flicking through routes still works naturally).
    /// On release we commit to whichever detent the gesture's predicted
    /// end-translation lands closer to.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .updating($dragTranslation) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let predicted = value.predictedEndTranslation.height
                let baseline: CGFloat = (detent == .collapsed) ? Self.collapseTravel : 0
                let projected = baseline + predicted

                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    detent = (projected > Self.collapseTravel / 2) ? .collapsed : .expanded
                }
            }
    }

    private func toggleDetent() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            detent = (detent == .expanded) ? .collapsed : .expanded
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Drag handle — tappable to toggle, draggable to scrub between
            // detents. Padded out to a wide hit area for finger-friendliness.
            Capsule()
                .fill(TaipeiTheme.divider)
                .frame(width: 38, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggleDetent)
                .gesture(dragGesture)

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(TaipeiTheme.brandTint)
                        .frame(width: 32, height: 32)
                    Image(systemName: "figure.walk")
                        .foregroundStyle(TaipeiTheme.brandDark)
                        .font(.system(size: 14, weight: .bold))
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.routesTitle)
                        .font(TaipeiTheme.Typography.title)
                        .foregroundStyle(TaipeiTheme.textPrimary)
                    Text(L10n.routesSubtitle)
                        .font(TaipeiTheme.Typography.caption)
                        .foregroundStyle(TaipeiTheme.textSecondary)
                }

                Spacer()

                if let best = viewModel.routes.first {
                    HStack(spacing: 4) {
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text("\(best.shadePercentage)\(L10n.shadedSuffix)")
                            .font(TaipeiTheme.Typography.caption)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(TaipeiTheme.brand, in: Capsule())
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
            .contentShape(Rectangle())
            .gesture(dragGesture)

            // Layer filter chip row — same control as the no-routes panel so
            // the user keeps quick access to toggles while reading results.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MapMarkerKind.allCases) { kind in
                        RouteSheetFilterChip(kind: kind)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 8)

            Divider().background(TaipeiTheme.divider)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(viewModel.routes.enumerated()), id: \.element.id) { index, route in
                        RouteCardView(
                            route: route,
                            rank: index + 1,
                            isShadiest: index == 0,
                            isSelected: viewModel.selectedRouteID == route.id,
                            onTap: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    viewModel.selectedRouteID = route.id
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }

            // Sticky "Start in Apple Maps" call-to-action — only shown once a
            // route is selected (which happens automatically as soon as routes
            // arrive).
            if viewModel.selectedRouteID != nil {
                startWalkingButton
            }
        }
        .frame(height: Self.expandedHeight)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(TaipeiTheme.surface)
                .shadow(color: .black.opacity(0.14), radius: 12, y: -4)
        )
        .offset(y: hideAmount)
        // Animate when the user releases mid-drag and we commit to a detent;
        // the live-drag updates flow through `dragTranslation` directly with
        // no animation so the sheet sticks to the finger.
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: detent)
    }

    // MARK: - Apple Maps deep link

    private var startWalkingButton: some View {
        Button(action: openInAppleMaps) {
            HStack(spacing: 12) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 20, weight: .bold))

                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.startWalkingChinese)
                        .font(.system(size: 20, weight: .bold))
                    Text(L10n.startWalkingSubtitle)
                        .font(.system(size: 11, weight: .medium))
                        .opacity(0.9)
                }

                Spacer()

                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 14, weight: .bold))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [TaipeiTheme.brand, TaipeiTheme.brandDark],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .shadow(color: TaipeiTheme.brand.opacity(0.40), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 18)
    }

    /// Open the user's selected destination in Apple Maps in walking mode.
    /// Prefers the `maps://` URL scheme (requires `LSApplicationQueriesSchemes`
    /// to whitelist `maps`); falls back to the universal `https://maps.apple.com`
    /// link, which always opens Apple Maps when installed and works in the
    /// simulator too.
    private func openInAppleMaps() {
        guard let coordinate = viewModel.destination?.location.coordinate else { return }
        let lat = coordinate.latitude
        let lng = coordinate.longitude

        // Primary deep link: maps:// scheme so Apple Maps handles it directly
        // without going through the browser.
        if let nativeURL = URL(string: "maps://?saddr=&daddr=\(lat),\(lng)&dirflg=w"),
           UIApplication.shared.canOpenURL(nativeURL) {
            UIApplication.shared.open(nativeURL, options: [:]) { success in
                if !success { Self.openHTTPSFallback(lat: lat, lng: lng) }
            }
            return
        }

        // Fallback: HTTPS universal link to Apple Maps.
        Self.openHTTPSFallback(lat: lat, lng: lng)
    }

    private static func openHTTPSFallback(lat: Double, lng: Double) {
        guard let url = URL(string: "https://maps.apple.com/?daddr=\(lat),\(lng)&dirflg=w"),
              UIApplication.shared.canOpenURL(url)
        else { return }
        UIApplication.shared.open(url)
    }
}

/// Same pill-chip control used in the no-routes bottom panel, factored out so
/// it can be reused in the route-results sheet.
private struct RouteSheetFilterChip: View {
    @Environment(RouteSearchViewModel.self) private var viewModel
    let kind: MapMarkerKind

    var body: some View {
        let isOn = viewModel.visibleMarkerKinds.contains(kind)

        Button {
            viewModel.toggleKind(kind, isOn: !isOn)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: kind.symbolName)
                    .font(.system(size: 10, weight: .semibold))
                Text(kind.displayName)
                    .font(TaipeiTheme.Typography.caption)
            }
            .foregroundStyle(isOn ? .white : TaipeiTheme.brand)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(isOn ? TaipeiTheme.brand : TaipeiTheme.surface)
            )
            .overlay(
                Capsule().stroke(TaipeiTheme.brand, lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }
}
