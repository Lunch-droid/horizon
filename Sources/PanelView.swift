import ServiceManagement
import SwiftUI

/// The whole app in one panel: countdown on top, then today, then the reminders.
struct PanelView: View {
    @Bindable var engine: Engine
    var topInset: CGFloat = 0   // room for the close button when shown as a window
    @State private var open: Reminder?
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?

    private enum Reminder { case eyes, walk, posture }

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(spacing: 10) {
                HealthCard(health: engine.health)
                eyes
                walk
                posture
                general
            }
            .padding(14)
        }
        .frame(width: 348)
        .tint(.sun)
        .onAppear {
            opensAtLogin = SMAppService.mainApp.status == .enabled
            // Don't start with the cursor in a number field, where a stray key would change it.
            DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
        }
    }

    // MARK: Countdown

    private var hero: some View {
        ZStack(alignment: .leading) {
            HorizonScene(progress: engine.progress, sunX: 0.8, horizon: 0.64, sunScale: 0.17)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 38, weight: .semibold).monospacedDigit())
                Text(subline)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                HStack(spacing: 8) {
                    Button("Look away") { engine.startNow(.eyes) }
                    Button("Walk") { engine.startNow(.walk) }
                    if engine.pause == nil {
                        Menu("Pause") {
                            Button("For 30 minutes") { engine.pause(minutes: 30) }
                            Button("For 1 hour") { engine.pause(minutes: 60) }
                            Button("Until I resume") { engine.pause(.indefinitely) }
                        }
                        .menuStyle(.button)
                        .menuIndicator(.hidden)
                    } else {
                        Button("Resume") { engine.resume() }
                    }
                }
                .buttonStyle(HeroPill())
                .fixedSize()
            }
            .foregroundStyle(.white)
            .padding(16)
            .padding(.top, topInset)
        }
        .frame(height: 168 + topInset)
        .environment(\.colorScheme, .dark)
    }

    private var headline: String {
        if engine.pause != nil { return "Paused" }
        if engine.waitingForCall { return "On a call" }
        guard let rest = engine.upNext, let left = engine.secondsLeft(rest) else { return "Off" }
        let s = Int(left.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private var subline: String {
        switch engine.pause {
        case .until(let date): return "Until \(date.formatted(date: .omitted, time: .shortened))"
        case .indefinitely: return "No breaks or sounds until you resume"
        case nil: break
        }
        if engine.waitingForCall { return "Your break starts when it ends" }
        switch engine.upNext {
        case .eyes: return "until you look away"
        case .walk: return "until your walk"
        case nil: return "Breaks are turned off"
        }
    }

    // MARK: Reminders

    private var eyes: some View {
        Card(title: "Eye breaks", symbol: "eye",
             summary: "\(engine.settings.eyesFor) sec every \(engine.settings.eyesEvery) min",
             isOn: $engine.settings.eyesOn, isOpen: isOpen(.eyes)) {
            NumberRow(label: "Every", unit: "min", value: $engine.settings.eyesEvery,
                      range: Settings.eyesEveryRange, step: 5)
            NumberRow(label: "Look away for", unit: "sec", value: $engine.settings.eyesFor,
                      range: Settings.eyesForRange, step: 5)
            SoundRow(label: "Sound at the end", sound: $engine.settings.eyesSound, preview: engine.preview)
        }
    }

    private var walk: some View {
        Card(title: "Walks", symbol: "figure.walk",
             summary: "\(engine.settings.walkFor) min every \(engine.settings.walkEvery) min",
             isOn: $engine.settings.walkOn, isOpen: isOpen(.walk)) {
            NumberRow(label: "Every", unit: "min", value: $engine.settings.walkEvery,
                      range: Settings.walkEveryRange, step: 5)
            NumberRow(label: "Walk for", unit: "min", value: $engine.settings.walkFor,
                      range: Settings.walkForRange, step: 1)
            SoundRow(label: "Sound at the end", sound: $engine.settings.walkSound, preview: engine.preview)
        }
    }

    private var posture: some View {
        Card(title: "Posture sound", symbol: "figure.stand", summary: postureSummary,
             isOn: $engine.settings.postureOn, isOpen: isOpen(.posture)) {
            Picker("Schedule", selection: $engine.settings.postureMode) {
                Text("Repeat").tag(PostureMode.interval)
                Text("Set minutes").tag(PostureMode.clock)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if engine.settings.postureMode == .interval {
                NumberRow(label: "Every", unit: "min", value: $engine.settings.postureEvery,
                          range: Settings.postureEveryRange, step: 5)
            } else {
                MinuteGrid(selected: $engine.settings.postureMinutes)
            }
            SoundRow(label: "Sound", sound: $engine.settings.postureSound, preview: engine.preview)
            Text(postureStatus)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Opening one card closes the others, so the panel stays short.
    private func isOpen(_ reminder: Reminder) -> Binding<Bool> {
        Binding(get: { open == reminder }, set: { open = $0 ? reminder : nil })
    }

    private var postureSummary: String {
        let settings = engine.settings
        if settings.postureMode == .interval { return "Every \(settings.postureEvery) min" }
        switch settings.postureMinutes.count {
        case 0: return "No minutes picked"
        case 1...4: return "At " + settings.postureMinutes.sorted().map { String(format: ":%02d", $0) }.joined(separator: " ")
        default: return "\(settings.postureMinutes.count) times an hour"
        }
    }

    private var postureStatus: String {
        if engine.pause != nil { return "Paused" }
        guard let next = engine.nextPosture else { return "Pick at least one minute of the hour." }
        return "Next at \(next.formatted(date: .omitted, time: .shortened))"
    }

    private var general: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text("Volume")
                Slider(value: $engine.settings.volume, in: 0.05...1)
                    .controlSize(.small)
                    .accessibilityLabel("Volume")
            }
            Toggle(isOn: $engine.settings.holdDuringCalls) {
                Text("Hold during calls").frame(maxWidth: .infinity, alignment: .leading)
            }
            .help("While an app is using your microphone, breaks wait and posture reminders are silent.")
            Toggle(isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin)) {
                Text("Open at login").frame(maxWidth: .infinity, alignment: .leading)
            }
            if let loginProblem {
                Text(loginProblem).font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Spacer()
                Button("Quit Horizon") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut("q")
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .font(.system(size: 13))
        .padding(.horizontal, 12)
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = SMAppService.mainApp.status == .requiresApproval
                ? "Allow Horizon in System Settings → General → Login Items." : nil
        } catch {
            loginProblem = "macOS didn't allow this. Add Horizon in System Settings → General → Login Items."
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: Pieces

private struct HealthCard: View {
    let health: Health

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Screen health").font(.system(size: 13, weight: .semibold))
                Spacer()
                if let score = health.score {
                    Text("\(Int((score * 100).rounded()))%").font(.system(size: 13, weight: .semibold).monospacedDigit())
                    Text("of breaks taken").font(.system(size: 11)).foregroundStyle(.secondary)
                } else {
                    Text("No breaks yet today").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Capsule().fill(.primary.opacity(0.1))
                .frame(height: 5)
                .overlay {
                    GeometryReader { area in
                        Capsule().fill(Color.sun).frame(width: area.size.width * (health.score ?? 0))
                    }
                }
                .accessibilityHidden(true)
            HStack {
                stat(screenTime, "on screen")
                stat(taken(health.eyesTaken, of: health.eyesDue), "eye breaks")
                stat(taken(health.walksTaken, of: health.walksDue), "walks")
            }
        }
        .padding(12)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var screenTime: String {
        let minutes = Int(health.screenSeconds / 60)
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }

    private func taken(_ count: Int, of due: Int) -> String { due == 0 ? "0" : "\(count) of \(due)" }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 14, weight: .medium).monospacedDigit())
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct Card<Content: View>: View {
    let title: String
    let symbol: String
    let summary: String
    @Binding var isOn: Bool
    @Binding var isOpen: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { isOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: symbol).frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title).fontWeight(.semibold)
                            Text(isOn ? summary : "Off").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Hides the settings" : "Shows the settings")
                Toggle(title, isOn: $isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            if isOpen { content.disabled(!isOn) }
        }
        .font(.system(size: 13))
        .padding(12)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct NumberRow: View {
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    private var clamped: Binding<Int> {
        Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, $0)) })
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            Spacer()
            TextField(label, value: clamped, format: .number)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .frame(width: 48)
            Text(unit).foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
            // Arrows land on multiples of the step; type a number for anything in between.
            Stepper(label) { clamped.wrappedValue = (value / step + 1) * step }
                onDecrement: { clamped.wrappedValue = ((value - 1) / step) * step }
                .labelsHidden()
        }
    }
}

private struct SoundRow: View {
    let label: String
    @Binding var sound: String
    let preview: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            Spacer()
            Picker(label, selection: $sound) {
                Text("None").tag("")
                Divider()
                ForEach(Sounds.names, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            Button { preview(sound) } label: { Image(systemName: "play.fill").font(.system(size: 10)) }
                .disabled(sound.isEmpty)
                .accessibilityLabel("Play \(sound)")
                .help("Play this sound")
        }
        .onChange(of: sound) { preview(sound) }
    }
}

private struct MinuteGrid: View {
    @Binding var selected: Set<Int>

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
            ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { minute in
                let on = selected.contains(minute)
                Button {
                    if on { selected.remove(minute) } else { selected.insert(minute) }
                } label: {
                    Text(String(format: ":%02d", minute))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .foregroundStyle(on ? Color.black.opacity(0.85) : .primary)
                        .background(on ? AnyShapeStyle(Color.sun) : AnyShapeStyle(.primary.opacity(0.07)),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(minute) minutes past the hour")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

private struct HeroPill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.white.opacity(configuration.isPressed ? 0.32 : 0.18), in: Capsule())
            .contentShape(Capsule())
    }
}
