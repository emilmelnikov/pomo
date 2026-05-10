import AppKit
import SwiftUI
import UserNotifications

@main
struct PomoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            PomodoroMenuView(controller: appDelegate.controller)
        } label: {
            MenuBarLabelView(controller: appDelegate.controller)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = PomodoroController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.prepareNotifications()
    }
}

struct PomodoroMenuView: View {
    @ObservedObject var controller: PomodoroController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(controller.phaseTitle)
                        .font(.headline)

                    Spacer()

                    CompletedPomodoroCounter(
                        count: controller.completedPomodoros,
                        onReset: { controller.resetCompletedPomodoros() }
                    )
                }

                Button {
                    controller.toggleTimerSeconds()
                } label: {
                    TimeDisplay(
                        seconds: controller.remainingSeconds,
                        size: 36,
                        weight: .semibold,
                        showsSeconds: controller.showsTimerSeconds
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(controller.showsTimerSeconds ? "Hide seconds" : "Show seconds")
                .accessibilityLabel(controller.showsTimerSeconds ? "Hide seconds" : "Show seconds")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                Button {
                    controller.startPomodoro()
                } label: {
                    Label("Start timer", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(controller.isRunning)
                .keyboardShortcut("s")

                Button(role: .destructive) {
                    controller.stopTimer()
                } label: {
                    Label("Stop timer", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!controller.isRunning)
                .keyboardShortcut(".")
            }

            if !controller.isRunning {
                VStack(alignment: .leading, spacing: 12) {
                    DurationControl(
                        title: "Pomodoro",
                        seconds: controller.pomodoroSeconds,
                        showsSeconds: controller.showsTimerSeconds,
                        canAdjust: { controller.canAdjustPomodoro(by: $0) },
                        onAdjust: { controller.adjustPomodoro(by: $0) }
                    )

                    DurationControl(
                        title: "Break",
                        seconds: controller.breakSeconds,
                        showsSeconds: controller.showsTimerSeconds,
                        canAdjust: { controller.canAdjustBreak(by: $0) },
                        onAdjust: { controller.adjustBreak(by: $0) }
                    )
                }
            }

            if let notificationStatus = controller.notificationStatus {
                Text(notificationStatus)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            Button("Quit Pomo") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 320)
    }
}

struct MenuBarLabelView: View {
    @ObservedObject var controller: PomodoroController

    var body: some View {
        Label(controller.menuBarTitle, systemImage: controller.menuBarSystemImage)
            .id("\(controller.menuBarTitle)-\(controller.menuBarSystemImage)")
    }
}

struct CompletedPomodoroCounter: View {
    let count: Int
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Label("\(count)", systemImage: "checkmark.circle.fill")
                .labelStyle(.titleAndIcon)

            Button {
                onReset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .imageScale(.medium)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .disabled(count == 0)
            .help("Reset completed pomodoros")
            .accessibilityLabel("Reset completed pomodoros")
        }
        .font(.body)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }
}

struct TimeDisplay: View {
    let seconds: Int
    let size: CGFloat
    let weight: Font.Weight
    var showsSeconds = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(showsSeconds ? clockMinutes : roundedMinutes)
                .foregroundStyle(.primary)

            if showsSeconds {
                Text(":")
                    .foregroundStyle(.secondary)
                Text(secondsComponent)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: size, weight: weight, design: .rounded))
        .monospacedDigit()
        .contentTransition(.numericText())
    }

    private var clockMinutes: String {
        String(format: "%02d", seconds / 60)
    }

    private var roundedMinutes: String {
        String(format: "%d", Int(ceil(Double(seconds) / 60)))
    }

    private var secondsComponent: String {
        String(format: "%02d", seconds % 60)
    }
}

struct DurationControl: View {
    let title: String
    let seconds: Int
    let showsSeconds: Bool
    let canAdjust: (Int) -> Bool
    let onAdjust: (Int) -> Void

    private let adjustments = [-30 * 60, -5 * 60, -60, 60, 5 * 60, 30 * 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                TimeDisplay(
                    seconds: seconds,
                    size: 13,
                    weight: .regular,
                    showsSeconds: showsSeconds
                )
            }

            HStack(spacing: 6) {
                ForEach(adjustments, id: \.self) { adjustment in
                    Button {
                        onAdjust(adjustment)
                    } label: {
                        Text(label(for: adjustment))
                            .font(.caption)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canAdjust(adjustment))
                    .controlSize(.small)
                }
            }
        }
    }

    private func label(for adjustment: Int) -> String {
        let minutes = abs(adjustment) / 60
        return adjustment > 0 ? "+\(minutes)" : "-\(minutes)"
    }
}

@MainActor
final class PomodoroController: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    enum Phase {
        case idle
        case pomodoro
        case breakTime
    }

    private enum NotificationAction: String {
        case pomodoroComplete
        case breakComplete
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var remainingSeconds: Int
    @Published private(set) var pomodoroSeconds: Int
    @Published private(set) var breakSeconds: Int
    @Published private(set) var completedPomodoros = 0
    @Published private(set) var showsTimerSeconds: Bool
    @Published private(set) var notificationStatus: String?

    private static let defaultPomodoroSeconds = 25 * 60
    private static let defaultBreakSeconds = 5 * 60
    private static let minimumDuration = 1
    private static let maximumPomodoroSeconds = 180 * 60
    private static let maximumBreakSeconds = 60 * 60
    private static let pomodoroSecondsKey = "pomodoroSeconds"
    private static let breakSecondsKey = "breakSeconds"
    private static let showsTimerSecondsKey = "showsTimerSeconds"
    private static let pomodoroMinutesKey = "pomodoroMinutes"
    private static let breakMinutesKey = "breakMinutes"

    private var timer: Timer?
    private var notificationPermissionGranted = false

    override init() {
        let savedPomodoroSeconds = Self.savedSeconds(
            forKey: Self.pomodoroSecondsKey,
            legacyMinutesKey: Self.pomodoroMinutesKey,
            defaultValue: Self.defaultPomodoroSeconds
        )
        let savedBreakSeconds = Self.savedSeconds(
            forKey: Self.breakSecondsKey,
            legacyMinutesKey: Self.breakMinutesKey,
            defaultValue: Self.defaultBreakSeconds
        )

        let clampedPomodoroSeconds = Self.clamp(savedPomodoroSeconds, minimum: Self.minimumDuration, maximum: Self.maximumPomodoroSeconds)
        let clampedBreakSeconds = Self.clamp(savedBreakSeconds, minimum: Self.minimumDuration, maximum: Self.maximumBreakSeconds)

        pomodoroSeconds = clampedPomodoroSeconds
        breakSeconds = clampedBreakSeconds
        remainingSeconds = clampedPomodoroSeconds
        showsTimerSeconds = Self.savedShowsTimerSeconds()

        super.init()
    }

    var isRunning: Bool {
        timer != nil
    }

    var phaseTitle: String {
        switch phase {
        case .idle:
            "Ready"
        case .pomodoro:
            "Pomodoro"
        case .breakTime:
            "Break"
        }
    }

    var menuBarTitle: String {
        switch phase {
        case .idle:
            "Pomo"
        case .pomodoro, .breakTime:
            timerDisplay
        }
    }

    var menuBarSystemImage: String {
        switch phase {
        case .idle:
            "stopwatch.fill"
        case .pomodoro:
            "flame.fill"
        case .breakTime:
            "leaf.fill"
        }
    }

    var timerDisplay: String {
        Self.durationDisplay(for: remainingSeconds)
    }

    var pomodoroDurationDisplay: String {
        Self.durationDisplay(for: pomodoroSeconds)
    }

    var breakDurationDisplay: String {
        Self.durationDisplay(for: breakSeconds)
    }

    private var pomodoroDurationDescription: String {
        Self.durationDescription(for: pomodoroSeconds)
    }

    private var breakDurationDescription: String {
        Self.durationDescription(for: breakSeconds)
    }

    func prepareNotifications() {
        guard Bundle.main.bundleIdentifier != nil else {
            notificationStatus = "Run Pomo as an app bundle to enable clickable notifications."
            NSLog("Skipping notification setup because this process is not running from an app bundle.")
            return
        }

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        Task {
            do {
                notificationPermissionGranted = try await center.requestAuthorization(options: [.alert, .sound])
                notificationStatus = notificationPermissionGranted ? nil : "Notifications are disabled for Pomo."
            } catch {
                notificationStatus = "Notification permission could not be requested."
                NSLog("Notification authorization failed: \(error.localizedDescription)")
            }
        }
    }

    func startPomodoro() {
        start(.pomodoro, duration: pomodoroSeconds)
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
        phase = .idle
        remainingSeconds = pomodoroSeconds
    }

    func adjustPomodoro(by seconds: Int) {
        pomodoroSeconds = adjustedDuration(
            pomodoroSeconds,
            by: seconds,
            maximum: Self.maximumPomodoroSeconds
        )
        UserDefaults.standard.set(pomodoroSeconds, forKey: Self.pomodoroSecondsKey)

        if phase == .idle {
            remainingSeconds = pomodoroSeconds
        }
    }

    func adjustBreak(by seconds: Int) {
        breakSeconds = adjustedDuration(
            breakSeconds,
            by: seconds,
            maximum: Self.maximumBreakSeconds
        )
        UserDefaults.standard.set(breakSeconds, forKey: Self.breakSecondsKey)
    }

    func canAdjustPomodoro(by seconds: Int) -> Bool {
        canAdjust(pomodoroSeconds, by: seconds, maximum: Self.maximumPomodoroSeconds)
    }

    func canAdjustBreak(by seconds: Int) -> Bool {
        canAdjust(breakSeconds, by: seconds, maximum: Self.maximumBreakSeconds)
    }

    func resetCompletedPomodoros() {
        completedPomodoros = 0
    }

    func toggleTimerSeconds() {
        showsTimerSeconds.toggle()
        UserDefaults.standard.set(showsTimerSeconds, forKey: Self.showsTimerSecondsKey)
    }

    private func start(_ newPhase: Phase, duration: Int) {
        timer?.invalidate()
        phase = newPhase
        remainingSeconds = duration

        timer = Timer(
            timeInterval: 1,
            target: self,
            selector: #selector(timerDidFire(_:)),
            userInfo: nil,
            repeats: true
        )

        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    @objc private func timerDidFire(_ timer: Timer) {
        tick()
    }

    private func tick() {
        guard remainingSeconds > 0 else {
            finishCurrentPhase()
            return
        }

        remainingSeconds -= 1

        if remainingSeconds == 0 {
            finishCurrentPhase()
        }
    }

    private func finishCurrentPhase() {
        timer?.invalidate()
        timer = nil

        switch phase {
        case .idle:
            remainingSeconds = pomodoroSeconds
        case .pomodoro:
            completedPomodoros += 1
            showNotification(
                title: "Pomodoro complete",
                body: "Click to start a \(breakDurationDescription) break.",
                action: .pomodoroComplete
            )
        case .breakTime:
            showNotification(
                title: "Break complete",
                body: "Click to start another \(pomodoroDurationDescription) pomodoro.",
                action: .breakComplete
            )
        }
    }

    private func showNotification(title: String, body: String, action: NotificationAction) {
        guard notificationPermissionGranted else {
            NSSound.beep()
            return
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["action": action.rawValue]

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                NSLog("Failed to show notification: \(error.localizedDescription)")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let rawAction = response.notification.request.content.userInfo["action"] as? String
        let action = rawAction.flatMap(NotificationAction.init(rawValue:))

        await handleNotificationAction(action)
    }

    private func handleNotificationAction(_ action: NotificationAction?) {
        switch action {
        case .pomodoroComplete:
            start(.breakTime, duration: breakSeconds)
        case .breakComplete:
            startPomodoro()
        case nil:
            break
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    private func adjustedDuration(_ duration: Int, by adjustment: Int, maximum: Int) -> Int {
        Self.clamp(duration + adjustment, minimum: Self.minimumDuration, maximum: maximum)
    }

    private func canAdjust(_ duration: Int, by adjustment: Int, maximum: Int) -> Bool {
        let adjusted = duration + adjustment
        return adjusted >= Self.minimumDuration && adjusted <= maximum
    }

    private static func savedSeconds(forKey key: String, legacyMinutesKey: String, defaultValue: Int) -> Int {
        let savedSeconds = UserDefaults.standard.integer(forKey: key)
        if savedSeconds > 0 {
            return savedSeconds
        }

        let savedMinutes = UserDefaults.standard.integer(forKey: legacyMinutesKey)
        if savedMinutes > 0 {
            return savedMinutes * 60
        }

        return defaultValue
    }

    private static func savedShowsTimerSeconds() -> Bool {
        if UserDefaults.standard.object(forKey: showsTimerSecondsKey) == nil {
            return true
        }

        return UserDefaults.standard.bool(forKey: showsTimerSecondsKey)
    }

    private static func clamp(_ value: Int, minimum: Int, maximum: Int) -> Int {
        min(max(value, minimum), maximum)
    }

    private static func durationDisplay(for seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private static func durationDescription(for seconds: Int) -> String {
        if seconds == 1 {
            return "1-second"
        }

        if seconds < 60 {
            return "\(seconds)-second"
        }

        if seconds % 60 == 0 {
            let minutes = seconds / 60
            return minutes == 1 ? "1-minute" : "\(minutes)-minute"
        }

        return durationDisplay(for: seconds)
    }
}
