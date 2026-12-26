// One observation workspace. Controls stay available while the result scrolls;
// collection is owned by the app, independent of this surface's lifetime.

import AppKit
import PeakmonCore
import PeakmonUI
import SwiftUI

struct FrameRateSurface: View {
    @Environment(FrameRateObservationStore.self) private var observation
    @Environment(\.peakmonTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var visibilityOverride: Bool? = nil

    @State private var visibility = MainWindowVisibility.shared
    @State private var selectedTime: Date?
    @State private var showsDetails = false
    @State private var controlBarHeight: CGFloat = 94
    @FocusState private var focusedScope: FrameRateScope?
    @Namespace private var scopeNamespace

    private var isSurfaceActive: Bool {
        visibilityOverride ?? visibility.isMainWindowActive
    }

    var body: some View {
        Group {
            if isSurfaceActive {
                activeContent
            } else {
                Color.clear
            }
        }
        .task {
            if visibilityOverride == nil, observation.session.startedAt == nil {
                observation.refreshApplications()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if visibilityOverride == nil {
                observation.refreshApplications()
            }
        }
        .onChange(of: observation.scope) { _, _ in observation.selectionChanged() }
        .onChange(of: observation.selectedApplicationID) { _, _ in observation.selectionChanged() }
        .onChange(of: observation.selectedSourceID) { _, _ in observation.selectionChanged() }
        .onChange(of: observation.session.startedAt) { _, _ in selectedTime = nil }
    }

    private var activeContent: some View {
        GeometryReader { proxy in
            let markerHeight: CGFloat = observation.session.markers.isEmpty ? 0 : 44
            let chartHeight = min(300, max(180, proxy.size.height - controlBarHeight - 12 - 254 - markerHeight))

            VStack(spacing: 12) {
                controlBar
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if height.isFinite, height > 0, abs(height - controlBarHeight) > 0.5 {
                            controlBarHeight = height
                        }
                    }
                ScrollView {
                    resultPanel(chartHeight: chartHeight)
                        .padding(.bottom, 24)
                }
            }
        }
        .frame(maxWidth: 1_600, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var controlBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                if theme == .isaac {
                    IsaacParchmentTag(
                        title: "Frame observation",
                        systemImage: "film",
                        tint: theme.primaryAccent(for: colorScheme),
                    )
                } else {
                    HStack(spacing: 8) {
                        PeakmonIconBadge(
                            systemImage: "film",
                            tint: theme.primaryAccent(for: colorScheme),
                            boxSize: 22,
                            glyphSize: 11,
                            role: .gpu,
                        )
                        Text("Frame observation")
                            .font(theme.isPixelArt ? .peakmonPixel(size: 12.5) : .headline)
                            .textCase(theme == .metro ? .lowercase : nil)
                            .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)
                    }
                }

                scopePicker

                Spacer(minLength: 12)

                primaryAction

                Button {
                    showsDetails.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("Observation details")
                .accessibilityLabel("Observation details")
                .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
                    observationDetails
                        .environment(\.locale, locale)
                }
            }

            HStack(spacing: 10) {
                if observation.scope == .desktop {
                    Label("Desktop presentation activity", systemImage: "display")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10.5) : .callout)
                } else {
                    applicationSelection
                }

                Spacer(minLength: 8)

                Label("60-second observation", systemImage: "timer")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }

            if observation.scope == .application, !observation.applicationSupported {
                inlineNotice("Application frame rate observation is unavailable on this Mac.")
            } else if observation.sources.count > 1, observation.selectedSourceID == nil {
                inlineNotice("Choose one presentation source, then start the observation.")
            } else if let message = observation.message {
                Label {
                    Text(LocalizedStringKey(message))
                        .textSelection(.enabled)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
        .padding(16)
        .peakmonGlassSurface(role: .banner)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    private var scopePicker: some View {
        let radius = theme.resolvedCornerRadius(99)
        return HStack(spacing: 4) {
            scopeButton(.desktop, title: "Desktop", icon: "display", radius: radius)
            scopeButton(.application, title: "Application", icon: "app.badge", radius: radius)
        }
        .padding(4)
        .background(
            theme.isPixelArt ? Color.black.opacity(0.42) : Color.secondary.opacity(0.12),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            if theme.usesSharpGeometry {
                Rectangle()
                    .strokeBorder(
                        theme == .terraria
                            ? Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.55)
                            : Color.black.opacity(0.65),
                        lineWidth: 1.5,
                    )
                    .allowsHitTesting(false)
            }
        }
        .disabled(observation.isRunning)
        .opacity(observation.isRunning ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Observation target")
        .onKeyPress(.leftArrow) { focusScope(.desktop) }
        .onKeyPress(.rightArrow) { focusScope(.application) }
    }

    private func scopeButton(_ scope: FrameRateScope, title: String, icon: String, radius: CGFloat) -> some View {
        let selected = observation.scope == scope
        let accent = theme.primaryAccent(for: colorScheme)

        return Button {
            _ = changeScope(scope)
        } label: {
            Label(LocalizedStringKey(title), systemImage: icon)
                .font(theme.isPixelArt
                      ? .peakmonPixel(size: 10)
                      : .system(size: 12, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected
                    ? (theme == .minecraft ? Color(red: 1.0, green: 0.88, blue: 0.36) : Color.primary)
                    : Color.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(theme == .minecraft ? Color(red: 0.30, green: 0.21, blue: 0.13) : accent.opacity(0.18))
                            .matchedGeometryEffect(id: "scope", in: scopeNamespace)
                            .overlay {
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .stroke(accent.opacity(theme == .liquidGlass ? 0.22 : 0.80), lineWidth: theme == .liquidGlass ? 0.5 : 1.5)
                            }
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .focused($focusedScope, equals: scope)
        .accessibilityLabel(Text(LocalizedStringKey(title)))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func changeScope(_ scope: FrameRateScope) -> KeyPress.Result {
        guard !observation.isRunning else { return .ignored }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            observation.scope = scope
        }
        return .handled
    }

    private func focusScope(_ scope: FrameRateScope) -> KeyPress.Result {
        guard focusedScope != nil, !observation.isRunning else { return .ignored }
        focusedScope = scope
        return changeScope(scope)
    }

    @ViewBuilder
    private var primaryAction: some View {
        let accent = theme.primaryAccent(for: colorScheme)
        let actionTitle: String = if observation.isRunning {
            observation.isStopping ? "Stopping observation" : "Stop observation"
        } else {
            observation.session.startedAt == nil ? "Start observation" : "Observe again"
        }
        let actionIcon: String = if observation.isRunning {
            "stop.fill"
        } else {
            observation.session.startedAt == nil ? "play.fill" : "arrow.clockwise"
        }
        let isEnabled = observation.isRunning ? observation.canStop : observation.canStart

        if theme == .liquidGlass {
            Button {
                if observation.isRunning { observation.stop() } else { observation.start() }
            } label: {
                Label(LocalizedStringKey(actionTitle), systemImage: actionIcon)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
            .disabled(!isEnabled)
        } else {
            Button {
                if observation.isRunning { observation.stop() } else { observation.start() }
            } label: {
                HStack(spacing: 6) {
                    if observation.isStopping {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: actionIcon)
                            .font(.system(size: 11, weight: .bold))
                    }
                    Text(LocalizedStringKey(actionTitle))
                        .font(theme.isPixelArt ? .peakmonPixel(size: 10.5) : .system(size: 12.5, weight: .semibold))
                        .textCase(theme == .metro ? .lowercase : nil)
                }
                .foregroundStyle(theme == .terraria ? Color(red: 0.08, green: 0.06, blue: 0.16) : Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    ZStack {
                        Rectangle().fill(theme == .minecraft ? Color(red: 0.24, green: 0.56, blue: 0.18) : accent)
                        if theme.isPixelArt {
                            Rectangle().strokeBorder(Color.black.opacity(0.9), lineWidth: 2)
                            Rectangle().inset(by: 2).strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.55)
        }
    }

    private var applicationSelection: some View {
        @Bindable var selection = observation

        return HStack(spacing: 8) {
            Menu {
                Picker("Application", selection: $selection.selectedApplicationID) {
                    Text("Choose an application").tag(nil as String?)
                    if let selectedID = observation.selectedApplicationID,
                       !observation.applications.contains(where: { $0.id == selectedID }) {
                        Text("Selected application is no longer running")
                            .tag(Optional(selectedID))
                            .disabled(true)
                    }
                    ForEach(observation.applications) { application in
                        Text(verbatim: applicationTitle(application))
                            .tag(Optional(application.id))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                choiceLabel(applicationMenuTitle, icon: "app.badge")
                    .frame(maxWidth: 230)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Application")
            .accessibilityValue(applicationMenuTitle)
            .help(applicationMenuTitle)
            .disabled(observation.isRunning)

            Button(action: observation.refreshApplications) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 28, height: 28)
                    .background(
                        .quaternary.opacity(0.35),
                        in: .rect(cornerRadius: theme.resolvedCornerRadius(99)),
                    )
            }
            .buttonStyle(.borderless)
            .help("Refresh applications")
            .accessibilityLabel("Refresh applications")
            .disabled(observation.isRunning)

            if observation.sources.count > 1 {
                Menu {
                    Picker("Presentation source", selection: $selection.selectedSourceID) {
                        Text("Choose a presentation source").tag(nil as String?)
                        ForEach(observation.sources) { source in
                            Text(verbatim: presentationSourceTitle(source))
                                .tag(Optional(source.id))
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    choiceLabel(sourceMenuTitle, icon: "rectangle.stack")
                        .frame(maxWidth: 260)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel("Presentation source")
                .accessibilityValue(sourceMenuTitle)
                .help(sourceMenuTitle)
                .disabled(observation.isRunning)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var applicationMenuTitle: Text {
        if let application = observation.applications.first(where: { $0.id == observation.selectedApplicationID }) {
            return Text(verbatim: applicationTitle(application))
        }
        return observation.selectedApplicationID == nil
            ? Text("Choose an application")
            : Text("Selected application is no longer running")
    }

    private var sourceMenuTitle: Text {
        if let source = observation.sources.first(where: { $0.id == observation.selectedSourceID }) {
            return Text(verbatim: presentationSourceTitle(source))
        }
        return Text("Choose a presentation source")
    }

    private func choiceLabel(_ title: Text, icon: String) -> some View {
        let radius = theme.resolvedCornerRadius(99)
        return HStack(spacing: 7) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
            title
                .lineLimit(1)
                .truncationMode(.middle)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .font(theme.isPixelArt ? .peakmonPixel(size: 10) : .system(size: 12, weight: .medium))
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            theme.isPixelArt ? Color.black.opacity(0.40) : Color.secondary.opacity(0.14),
            in: .rect(cornerRadius: radius),
        )
        .overlay {
            RoundedRectangle(cornerRadius: radius)
                .stroke(Color.gray.opacity(theme.isPixelArt ? 0.35 : 0.18), lineWidth: theme.isPixelArt ? 1.2 : 0.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: radius))
        .accessibilityElement(children: .combine)
    }

    private func applicationTitle(_ application: FrameRateApplicationTarget) -> String {
        let duplicate = observation.applications.contains {
            $0.id != application.id && $0.name == application.name
        }
        return duplicate ? "\(application.name) · PID \(application.identity.pid)" : application.name
    }

    private func presentationSourceTitle(_ source: FrameRateSource) -> String {
        let ambiguous = observation.sources.contains { $0.id != source.id && $0.name == source.name }
        guard ambiguous else { return source.name }
        let process = source.processIdentity.map { " · PID \($0.pid)" } ?? ""
        return "\(source.name)\(process) · \(source.layerID?.suffix(8) ?? "")"
    }

    private func resultPanel(chartHeight: CGFloat) -> some View {
        let accent = theme.primaryAccent(for: colorScheme)

        return VStack(alignment: .leading, spacing: theme == .minecraft ? 16 : 15) {
            resultHeader(accent: accent)

            if observation.session.readings.isEmpty {
                emptyState
            } else {
                readingSummary
                resultDivider

                HStack(spacing: 10) {
                    DashboardSectionLabel(title: "Frame rate trend")
                    Spacer(minLength: 8)
                    if selectedTime != nil {
                        Button {
                            selectedTime = nil
                        } label: {
                            Label("Clear selection", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    }
                }

                FrameRateObservationChart(
                    session: observation.session,
                    elapsed: observation.elapsed,
                    selectedTime: $selectedTime,
                )
                .frame(height: chartHeight)
            }

            if !observation.session.markers.isEmpty {
                markerRow
            }

            if !observation.session.readings.isEmpty {
                resultFooter
            }
        }
        .padding(.top, theme == .minecraft ? 9.5 : (theme.isPixelArt ? 12 : 20))
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .peakmonGlassSurface(
            tint: accent,
            tintOpacity: 0.06,
            showsMaterialHeader: true,
            role: .gpu,
        )
        .environment(\.peakmonCardRole, .gpu)
        .peakmonSurfaceStroke(Color.gray.opacity(0.18), cornerRadius: 14, lineWidth: 0.5)
        .peakmonSurfaceClip(cornerRadius: 14)
    }

    @ViewBuilder
    private func resultHeader(accent: Color) -> some View {
        switch theme {
        case .minecraft:
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    PeakmonIconBadge(systemImage: "chart.xyaxis.line", tint: accent, boxSize: 17, glyphSize: 10, role: .gpu)
                    Text("Observation results")
                        .peakmonCardTitle()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(PeakmonCardRole.gpu.minecraftBodyColor(isDark: true))
                .overlay {
                    ZStack {
                        Rectangle().strokeBorder(Color.black.opacity(0.92), lineWidth: 2)
                        Rectangle().inset(by: 2).strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    }
                }

                Spacer(minLength: 12)
                statusIndicator
                addMarkButton
            }
            .frame(height: 29)

        case .isaac:
            HStack(spacing: 10) {
                IsaacParchmentTag(
                    title: "Observation results",
                    systemImage: "chart.xyaxis.line",
                    tint: accent,
                )
                PeakmonPixelSprite("isaac_brimstone", size: 24)
                Spacer(minLength: 12)
                statusIndicator
                addMarkButton
            }
            .frame(height: 30)

        case .terraria, .liquidGlass, .metro:
            HStack(spacing: 12) {
                PeakmonIconBadge(
                    systemImage: "chart.xyaxis.line",
                    tint: accent,
                    boxSize: 22,
                    glyphSize: 11,
                    role: .gpu,
                )
                Text("Observation results")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 12) : .headline)
                    .textCase(theme == .metro ? .lowercase : nil)
                    .shadow(color: theme.isPixelArt ? .black.opacity(0.9) : .clear, radius: 0, x: 1.5, y: 1.5)

                Spacer(minLength: 12)
                statusIndicator
                addMarkButton
            }
        }
    }

    @ViewBuilder
    private var addMarkButton: some View {
        if observation.isRunning {
            Button(action: observation.mark) {
                Label("Add mark", systemImage: "flag")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!observation.canMark)
            .help(observation.session.markers.count >= 60 ? "The mark limit has been reached." : "Add mark")
        }
    }

    @ViewBuilder
    private var resultDivider: some View {
        if theme == .terraria {
            Rectangle().fill(Color(red: 0.94, green: 0.75, blue: 0.30).opacity(0.32)).frame(height: 1)
        } else if theme == .isaac {
            Rectangle().fill(Color.black.opacity(0.50)).frame(height: 1.5)
        } else if theme == .minecraft {
            Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
        } else {
            Divider().opacity(0.45)
        }
    }

    private var statusIndicator: some View {
        let accent = theme.primaryAccent(for: colorScheme)
        return HStack(spacing: 6) {
            if observation.isPreparing || observation.isStopping {
                ProgressView().controlSize(.mini)
            } else if theme.usesSharpGeometry {
                Rectangle()
                    .fill(observation.isRunning ? accent : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
            } else {
                Circle()
                    .fill(observation.isRunning ? accent : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
            }
            Text(LocalizedStringKey(observation.statusTitle))
                .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                .foregroundStyle(.secondary)
        }
    }

    private var emptyState: some View {
        let accent = theme.primaryAccent(for: colorScheme)
        return HStack(alignment: .center, spacing: 16) {
            PeakmonIconBadge(
                systemImage: observation.isRunning ? "waveform.path" : "chart.xyaxis.line",
                tint: accent,
                boxSize: 38,
                glyphSize: 18,
                role: .gpu,
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(LocalizedStringKey(emptyTitle))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 12) : .callout.weight(.semibold))
                Text(LocalizedStringKey(emptyDescription))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
    }

    private var emptyTitle: String {
        if observation.scope == .application, !observation.applicationSupported { return "Application observation unavailable" }
        if observation.isStopping { return "Finishing observation" }
        if observation.isPreparing { return "Finding a presentation source" }
        if observation.isRunning { return "Waiting for the first reading" }
        if observation.statusTitle != "Not started" { return "No readings recorded" }
        if observation.scope == .application, observation.selectedApplicationID == nil { return "Choose an application" }
        if observation.sources.count > 1, observation.selectedSourceID == nil { return "Choose a source to continue" }
        return "Ready to observe"
    }

    private var emptyDescription: String {
        if observation.scope == .application, !observation.applicationSupported { return "Application observation requires macOS 27 or later and a readable Metal source. You can switch to Desktop to check display activity." }
        if observation.isStopping { return "Keeping this observation's results." }
        if observation.isPreparing { return "The observation will begin when a readable source is found." }
        if observation.isRunning { return "Keep the target active. The trend appears when a valid measurement arrives." }
        if observation.statusTitle != "Not started" { return "Choose a target and try again while it is displaying new frames." }
        if observation.scope == .application, observation.selectedApplicationID == nil { return "Choose an application above, then start while it is rendering." }
        if observation.sources.count > 1, observation.selectedSourceID == nil { return "Each source is measured separately. Select one above and start." }
        return "Start here, then switch to the app or animation you want to check. Peakmon keeps recording."
    }

    private var readingSummary: some View {
        let accent = theme.primaryAccent(for: colorScheme)
        return HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(observation.isRunning ? "Latest window" : "Last reading"))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: observation.latestReading.map { String(format: "%.1f", $0.framesPerSecond) } ?? "—")
                        .peakmonHeroNumber(size: 42)
                    Text("FPS")
                        .font(theme.isPixelArt ? .peakmonPixel(size: 13) : .callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                if let source = observation.session.source {
                    Text(LocalizedStringKey(source.name))
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            if let interval = observation.latestReading?.frameIntervalMilliseconds {
                FooterStatView(
                    title: "Mean frame-on-glass interval",
                    value: String(format: "%.2f ms", interval),
                    color: .primary,
                )
            }

            VStack(alignment: .trailing, spacing: 8) {
                Text(verbatim: String(format: "%.1f / 60 s", min(60, max(0, observation.elapsed))))
                    .font(theme.isPixelArt ? .peakmonPixel(size: 11) : .callout.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                ProportionalBarView(
                    fraction: observation.elapsed / FrameRateObservationSession.observationDuration,
                    color: accent,
                    height: 6,
                    backgroundOpacity: 0.16,
                    showsOrnateCrest: false,
                )
                .frame(width: 136)
                .accessibilityLabel("Elapsed")
                .accessibilityValue(Text(verbatim: String(format: "%.1f s", observation.elapsed)))
            }
        }
    }

    private var resultFooter: some View {
        HStack(spacing: 10) {
            if observation.isRunning, let latest = observation.session.readings.last {
                Label {
                    if observation.latestReading != nil {
                        Text("Reading age")
                        + Text(verbatim: String(format: " %.1f s", max(0, Date.now.timeIntervalSince(latest.intervalEnd))))
                    } else {
                        Text("Waiting for a new reading")
                    }
                } icon: {
                    Image(systemName: observation.isDelayed ? "clock" : "checkmark.circle")
                }
            } else {
                Label("Results stay until you change the target or observe again.", systemImage: "checkmark.circle")
            }
            Spacer(minLength: 8)
            Text("Hover to inspect · Click to keep a reading")
        }
        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
        .foregroundStyle(.secondary)
    }

    private var markerRow: some View {
        let radius = theme.resolvedCornerRadius(99)
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Text("Marks")
                    .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption)
                    .foregroundStyle(.secondary)
                ForEach(Array(observation.session.markers.enumerated()), id: \.element.id) { index, marker in
                    let isActive = selectedTime == marker.timestamp
                    Button {
                        selectedTime = isActive ? nil : marker.timestamp
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "flag.fill")
                            Text(verbatim: String(format: "%02d · %.1f s", index + 1, marker.timestamp.timeIntervalSince(observation.session.startedAt ?? marker.timestamp)))
                                .monospacedDigit()
                        }
                        .font(theme.isPixelArt ? .peakmonPixel(size: 9.5) : .caption.weight(.medium))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            theme.isPixelArt ? Color.black.opacity(isActive ? 0.58 : 0.36) : .orange.opacity(isActive ? 0.18 : 0.08),
                            in: .rect(cornerRadius: radius),
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: radius)
                                .stroke(.orange.opacity(isActive ? 0.80 : 0.28), lineWidth: theme.isPixelArt ? 1.5 : 0.5)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Mark \(index + 1)"))
                    .accessibilityValue(Text(verbatim: String(format: "%.1f s", marker.timestamp.timeIntervalSince(observation.session.startedAt ?? marker.timestamp))))
                    .accessibilityAddTraits(isActive ? [.isSelected] : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func inlineNotice(_ key: String) -> some View {
        Label {
            Text(LocalizedStringKey(key))
        } icon: {
            Image(systemName: "info.circle")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var observationDetails: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Observation details", systemImage: "info.circle")
                .font(.headline)

            Text("What this measures")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if observation.scope == .desktop {
                Text("Display swap events from one fixed counter source. A low rate on a static desktop is expected. Application FPS and display refresh rate describe different activity.")
            } else {
                Text("Presented frames from one readable application source. Layers are never added together. An application without a readable source cannot be observed.")
            }

            Text("Each point is the average for its recorded window. Gaps mean no measurement; this chart does not score stutters.")
                .foregroundStyle(.secondary)

            if let source = observation.session.source {
                Divider()
                detailRow("Source", value: source.name)
                if let identity = source.processIdentity {
                    detailRow("PID", value: String(identity.pid))
                }
                if let layerID = source.layerID {
                    detailRow("Layer", value: layerID)
                } else {
                    detailRow("Counter source", value: source.id)
                }
                detailRow("Recorded windows", value: String(observation.session.readings.count))
                if let reading = observation.session.readings.last {
                    detailRow("Window", value: String(format: "%.2f s", reading.duration))
                }
            }
        }
        .font(.callout)
        .padding(20)
        .frame(width: 360, alignment: .leading)
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(LocalizedStringKey(title))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(LocalizedStringKey(value))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.caption)
    }
}
