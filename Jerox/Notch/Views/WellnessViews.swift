import SwiftUI

extension WellnessKind {
    var symbol: String {
        switch self { case .water: "drop.fill"; case .eyes: "eye.fill"; case .posture: "figure.seated.side"; case .breathe: "wind" }
    }
    var tint: Color {
        switch self { case .water: JeroxInk.cyan; case .eyes: JeroxInk.emerald; case .posture: JeroxInk.magenta; case .breathe: JeroxInk.violet }
    }
    var title: String {
        switch self { case .water: "I'm getting thirsty"; case .eyes: "Look far, far away"; case .posture: "Un-shrimp yourself"; case .breathe: "Breathe with me" }
    }
    var line: String {
        switch self {
        case .water: "One glass for you, one smile for me."
        case .eyes: "Find something 6 metres away. I'll count."
        case .posture: "Back long, shoulders down, chin in."
        case .breathe: "In as I grow, out as I shrink."
        }
    }
    var button: String {
        switch self { case .water: "I drank"; case .eyes: "Start \(seconds) s"; case .posture: "I'm tall now"; case .breathe: "Start \(seconds / 60) min" }
    }
    var cheer: String {
        switch self { case .water: "Glug! Delicious"; case .eyes: "Eyes like new"; case .posture: "Look at you, tall one"; case .breathe: "Calm as a lake" }
    }
    /// How long the break itself takes; nothing to wait for with water and posture.
    var seconds: Int {
        switch self { case .eyes: WidgetNumber.eyesSeconds.value; case .breathe: WidgetNumber.breatheMinutes.value * 60; default: 0 }
    }
}

// MARK: - Characters

/// One little friend per break. `mood` runs from 0 (needs the break) to 1 (just had it).
struct BreakBuddy: View, Animatable {
    var kind: WellnessKind
    var mood: Double
    var animatableData: Double {
        get { mood }
        set { mood = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: MotionTokens.shouldReduceMotion)) { time in
            let t = MotionTokens.shouldReduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let side = min(size.width, size.height)
                context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
                context.scaleBy(x: side / 100, y: side / 100)   // drawn on a 100 × 100 sheet
                switch kind {
                case .water: water(context, t)
                case .eyes: eyes(context, t)
                case .posture: posture(context, t)
                case .breathe: breathe(context, t)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func water(_ context: GraphicsContext, _ t: Double) {
        var glass = Path()
        glass.move(to: CGPoint(x: 22, y: 12)); glass.addLine(to: CGPoint(x: 30, y: 84))
        glass.addQuadCurve(to: CGPoint(x: 38, y: 92), control: CGPoint(x: 31, y: 92))
        glass.addLine(to: CGPoint(x: 62, y: 92))
        glass.addQuadCurve(to: CGPoint(x: 70, y: 84), control: CGPoint(x: 69, y: 92))
        glass.addLine(to: CGPoint(x: 78, y: 12))
        var closed = glass
        closed.closeSubpath()
        context.fill(closed, with: .color(.white.opacity(0.08)))

        let top = 82 - 58 * min(1, max(0.08, mood))
        for (shift, opacity) in [(1.6, 0.45), (0.0, 1.0)] {
            var wave = Path()
            wave.move(to: CGPoint(x: 0, y: 100))
            for x in stride(from: 0.0, through: 100, by: 4) { wave.addLine(to: CGPoint(x: x, y: top + 2.6 * sin(x / 9 + t * 3 + shift))) }
            wave.addLine(to: CGPoint(x: 100, y: 100))
            var inside = context
            inside.clip(to: closed)
            inside.opacity = opacity
            inside.fill(wave, with: .linearGradient(Gradient(colors: [JeroxInk.cyan, JeroxInk.accent]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: 92)))
            for i in 0..<4 where mood > 0.2 {   // bubbles
                let rise = (t * 0.35 + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
                let y = 90 - rise * (90 - top)
                inside.fill(Path(ellipseIn: CGRect(x: 36 + Double(i) * 8 + sin(t * 2 + Double(i)) * 2, y: y, width: 3.4, height: 3.4)), with: .color(.white.opacity(0.5 * (1 - rise))))
            }
        }
        context.stroke(glass, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
        face(context, at: CGPoint(x: 50, y: 56), t)
    }

    private func eyes(_ context: GraphicsContext, _ t: Double) {
        let look = CGPoint(x: 7 * sin(t * 0.9) * (1 - mood) + 0, y: mood > 0.5 ? -6 : 3 * cos(t * 0.6))
        let blink = blinks(t) ? 0.12 : 1
        for x in [29.0, 71.0] {
            let open = CGRect(x: x - 19, y: 50 - 23 * blink, width: 38, height: 46 * blink)
            context.fill(Path(ellipseIn: open), with: .color(.white))
            guard blink == 1 else { continue }
            if mood < 0.5 {   // tired: small red lines
                for angle in [2.6, 3.0, 3.4] {
                    var vein = Path()
                    vein.move(to: CGPoint(x: x + cos(angle) * 18, y: 50 + sin(angle) * 20)); vein.addLine(to: CGPoint(x: x + cos(angle) * 11, y: 50 + sin(angle) * 11))
                    context.stroke(vein, with: .color(JeroxInk.coral.opacity(0.8)), lineWidth: 1.4)
                }
            }
            let iris = CGRect(x: x - 11 + look.x, y: 39 + look.y, width: 22, height: 22)
            context.fill(Path(ellipseIn: iris), with: .linearGradient(Gradient(colors: [JeroxInk.emerald, JeroxInk.cyan]), startPoint: iris.origin, endPoint: CGPoint(x: iris.maxX, y: iris.maxY)))
            context.fill(Path(ellipseIn: iris.insetBy(dx: 5, dy: 5)), with: .color(.black))
            context.fill(Path(ellipseIn: CGRect(x: iris.minX + 5, y: iris.minY + 4, width: 5, height: 5)), with: .color(.white))
        }
        for x in [29.0, 71.0] {   // eyebrows go up when happy
            var brow = Path()
            let y = 20 - 7 * mood
            brow.move(to: CGPoint(x: x - 12, y: y + 3)); brow.addQuadCurve(to: CGPoint(x: x + 12, y: y + 3), control: CGPoint(x: x, y: y - 5))
            context.stroke(brow, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        }
    }

    /// Sits on a stool: curled up like a shrimp at 0, straight as a candle at 1.
    private func posture(_ context: GraphicsContext, _ t: Double) {
        let slump = 1 - mood, sway = 1.2 * sin(t * 1.6)
        let hip = CGPoint(x: 40, y: 74)
        let neck = CGPoint(x: 42 + 24 * slump + sway, y: 38 + 14 * slump)
        let limb = StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round)
        let color = GraphicsContext.Shading.linearGradient(Gradient(colors: [JeroxInk.magenta, JeroxInk.violet]), startPoint: neck, endPoint: CGPoint(x: 40, y: 96))

        context.fill(Path(roundedRect: CGRect(x: 24, y: 80, width: 32, height: 5), cornerRadius: 2.5), with: .color(.white.opacity(0.55)))
        for x in [30.0, 50.0] { context.fill(Path(CGRect(x: x - 1.5, y: 84, width: 3, height: 13)), with: .color(.white.opacity(0.35))) }
        var leg = Path()
        leg.move(to: hip); leg.addLine(to: CGPoint(x: 66, y: 74)); leg.addLine(to: CGPoint(x: 66, y: 94)); leg.addLine(to: CGPoint(x: 73, y: 94))
        context.stroke(leg, with: color, style: StrokeStyle(lineWidth: 8.5, lineCap: .round, lineJoin: .round))
        var back = Path()
        back.move(to: hip)
        back.addQuadCurve(to: neck, control: CGPoint(x: 40 - 22 * slump, y: 52))
        context.stroke(back, with: color, style: limb)
        var arm = Path()
        let shoulder = CGPoint(x: neck.x - 2 * slump, y: neck.y + 8)
        arm.move(to: shoulder); arm.addQuadCurve(to: CGPoint(x: 66, y: 68), control: CGPoint(x: shoulder.x + 6, y: 68))
        context.stroke(arm, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        let head = CGPoint(x: neck.x + 4 + 7 * slump, y: neck.y - 17 + 6 * slump)
        context.fill(Path(ellipseIn: CGRect(x: head.x - 15, y: head.y - 15, width: 30, height: 30)), with: color)
        var small = context
        small.translateBy(x: head.x + 3, y: head.y)
        small.scaleBy(x: 0.72, y: 0.72)
        face(small, at: .zero, t)
    }

    /// A flower that opens for four seconds and closes for four.
    private func breathe(_ context: GraphicsContext, _ t: Double) {
        let open = 0.5 - 0.5 * cos(t * .pi / 4)
        for i in 0..<6 {
            let angle = Double(i) * .pi / 3 + open * 0.8
            let distance = 6 + 17 * open, r = 13 + 9 * open
            let c = CGPoint(x: 50 + cos(angle) * distance, y: 50 + sin(angle) * distance)
            context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .linearGradient(Gradient(colors: [JeroxInk.violet.opacity(0.5), JeroxInk.cyan.opacity(0.4)]), startPoint: .zero, endPoint: CGPoint(x: 100, y: 100)))
        }
        face(context, at: CGPoint(x: 50, y: 50), t)
    }

    private func blinks(_ t: Double) -> Bool { t.truncatingRemainder(dividingBy: 3.4) < 0.13 && t != 0 }

    /// Two dots and a mouth that turns from a frown into a smile.
    private func face(_ context: GraphicsContext, at c: CGPoint, _ t: Double) {
        let tall = blinks(t) ? 1.2 : 6.4
        for x in [-9.0, 9.0] { context.fill(Path(ellipseIn: CGRect(x: c.x + x - 2.6, y: c.y - tall / 2 - 2, width: 5.2, height: tall)), with: .color(.white)) }
        var mouth = Path()
        mouth.move(to: CGPoint(x: c.x - 5.5, y: c.y + 7)); mouth.addQuadCurve(to: CGPoint(x: c.x + 5.5, y: c.y + 7), control: CGPoint(x: c.x, y: c.y + 7 + (mood * 2 - 0.8) * 7))
        context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
    }
}

/// Paper bits thrown from the middle, once.
private struct Confetti: View {
    let start = Date()
    private static let colors = [JeroxInk.cyan, JeroxInk.magenta, JeroxInk.amber, JeroxInk.emerald, JeroxInk.violet, .white]

    var body: some View {
        TimelineView(.animation) { time in
            let t = time.date.timeIntervalSince(start)
            Canvas { context, size in
                guard t < 2 else { return }
                for i in 0..<34 {
                    let n = Double(i), angle = n * 2.399, speed = 90 + 70 * abs(sin(n * 12.9898))
                    let x = size.width * 0.17 + cos(angle) * speed * t
                    let y = size.height * 0.5 + (sin(angle) * speed - 60) * t + 130 * t * t
                    var bit = context
                    bit.translateBy(x: x, y: y)
                    bit.rotate(by: .radians(t * 6 + n))
                    bit.opacity = max(0, 1 - t / 1.8)
                    bit.fill(Path(roundedRect: CGRect(x: -2.5, y: -1.5, width: 6, height: 3.4), cornerRadius: 1), with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - The break in the notch

struct BreakView: View {
    let kind: WellnessKind
    var state: NotchState
    @State private var left: Int?
    @State private var earned: Int?
    #if JEROX_HARNESS
    static var harnessEarned: Int?
    #endif

    private var notch: NotchWindowController? { AppDelegate.shared?.notch }
    private var done: Bool { earned != nil }

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(RadialGradient(colors: [kind.tint.opacity(0.45), kind.tint.opacity(0)], center: .center, startRadius: 4, endRadius: 58))
                if let left {
                    Circle().stroke(.white.opacity(0.1), lineWidth: 4).padding(6)
                    Circle().trim(from: 0, to: Double(left) / Double(kind.seconds)).stroke(kind.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(6)
                        .animation(.linear(duration: 1), value: left)
                }
                BreakBuddy(kind: kind, mood: done || left != nil ? 1 : 0.12).padding(left == nil ? 6 : 22)
            }
            .frame(width: 106, height: 106)

            VStack(alignment: .leading, spacing: 4) {
                Text(done ? kind.cheer : left.map { "\($0)" } ?? kind.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                Text(done ? reward : kind.line)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                level.padding(.vertical, 4)
                if !done && left == nil {
                    HStack(spacing: 8) {
                        Button(kind.button) { kind.seconds > 0 ? count() : finish() }
                            .buttonStyle(ChunkyButtonStyle(tint: kind.tint))
                        Button("In 5 min") { notch?.snooze(kind) }
                            .buttonStyle(ChunkyButtonStyle())
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .overlay { if let earned, earned > 0, !MotionTokens.shouldReduceMotion { Confetti() } }
        #if JEROX_HARNESS
        .onAppear { earned = Self.harnessEarned }
        .onReceive(NotificationCenter.default.publisher(for: .init("harnessTakeBreak"))) { _ in kind.seconds > 0 ? count() : finish() }
        #endif
    }

    private var reward: String {
        let points = (earned ?? 0) > 0 ? "+\(earned ?? 0) points" : "Already counted a moment ago"
        return kind == .water ? "\(points) · glass \(NotchPreferences.waterCupsToday) of \(WidgetNumber.waterGoal.value)" : points
    }

    private var level: some View {
        HStack(spacing: 8) {
            Text("Level \(state.wellness.level)")
            WidgetProgressBar(fraction: state.wellness.progress, tint: kind.tint)
                .frame(width: 92)
                .animation(MotionTokens.open, value: state.wellness.progress)
            if state.wellness.streak() > 0 {
                Label("\(state.wellness.streak())", systemImage: "flame.fill").labelStyle(.titleAndIcon).foregroundStyle(JeroxInk.amber)
                    .accessibilityLabel("\(state.wellness.streak()) days in a row")
            }
        }
        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(.white.opacity(0.8))
    }

    private func count() {
        left = kind.seconds
        notch?.holdPeek(Double(kind.seconds) + 4)
        Task { @MainActor in
            while let now = left, now > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard state.notificationPeek?.reminder == kind, state.mode == .notificationPeek else { return }
                withAnimation(.snappy) { left = now - 1 }
            }
            left = nil
            finish()
        }
    }

    private func finish() {
        let points = notch?.finish(kind) ?? 0
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { earned = points }
        notch?.holdPeek(2.8)
    }
}

/// A round button that gives way when pressed.
struct ChunkyButtonStyle: ButtonStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(tint == nil ? .white.opacity(0.85) : .black)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(tint ?? .white.opacity(0.12), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

// MARK: - Widgets

/// A break as a tile: the friend, one word, and a tap to take it.
struct BreakTile: View {
    var kind: WellnessKind
    var title: String
    var mood: Double
    var progress: Double?

    var body: some View {
        VStack(spacing: 3) {
            BreakBuddy(kind: kind, mood: mood).frame(height: 46)
            Text(title)
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.75)
            if let progress { WidgetProgressBar(fraction: progress, tint: kind.tint).padding(.horizontal, 4) }
        }
        .padding(7)
        .frame(maxWidth: .infinity)
        .frame(height: WidgetMetrics.height)
        .widgetSurface(tint: kind.tint)
    }
}

struct LiveBreakTile: View {
    let kind: WellnessKind
    var state: NotchState
    @State private var left: Int?

    var body: some View {
        TimelineView(.everyMinute) { time in
            Button(action: tap) { tile(time.date) }
                .buttonStyle(WidgetPressStyle())
                .help(help)
        }
    }

    private func tile(_ now: Date) -> some View {
        let _ = state.themeVersion   // the goal or the times may have changed
        let cups = NotchPreferences.waterCupsToday, goal = WidgetNumber.waterGoal.value
        let full = min(1, Double(cups) / Double(goal))
        let every = Double((kind == .eyes ? WidgetNumber.eyesEvery : .postureEvery).value)
        // Fresh right after a break, needy after the usual time between two.
        let since = state.wellness.last[kind.rawValue].map { now.timeIntervalSince($0) / 60 }
        let mood = left != nil ? 1 : 1 - min(1, (since ?? every) / every)
        let title: String = if let left { "\(left) s" } else {
            switch kind {
            case .water: "\(cups) of \(goal)"
            case .posture: mood > 0.6 ? "Tall" : mood > 0.25 ? "Slipping" : "Shrimp"
            case .eyes: mood > 0.4 ? "Rested" : "Rest us"
            case .breathe: "Breathe"
            }
        }
        return BreakTile(kind: kind, title: title, mood: kind == .water ? full : kind == .breathe ? 1 : mood,
                         progress: left.map { 1 - Double($0) / Double(kind.seconds) } ?? (kind == .water ? full : nil))
    }

    private var help: String {
        switch kind {
        case .water: "Tap to log a glass of water"
        case .posture: "Tap when you sit up straight"
        case .eyes: "Tap and look into the distance for \(kind.seconds) seconds"
        case .breathe: "Tap for calm breathing, \(kind.seconds / 60) min"
        }
    }

    private func tap() {
        guard kind.seconds > 0 else { return done() }
        guard left == nil else { left = nil; return }
        left = kind.seconds
        Task { @MainActor in
            while let now = left, now > 0 {
                try? await Task.sleep(for: .seconds(1))
                if left != nil { withAnimation { left = now - 1 } }
            }
            if left == 0 { done() }
            left = nil
        }
    }

    private func done() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
            AppDelegate.shared?.notch.finish(kind)
            state.themeVersion += 1
        }
    }
}

/// Level, points today and the streak.
struct PointsTile: View {
    var wellness: Wellness

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().stroke(JeroxInk.amber.opacity(0.2), lineWidth: 5)
                Circle().trim(from: 0, to: max(0.03, wellness.progress))
                    .stroke(AngularGradient(colors: [JeroxInk.amber, JeroxInk.magenta], center: .center), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: -2) {
                    Text("LV").font(.system(size: 7, weight: .heavy))
                    Text("\(wellness.level)").font(.system(size: 17, weight: .heavy, design: .rounded))
                }
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Label("\(wellness.streak())", systemImage: "flame.fill").foregroundStyle(JeroxInk.amber)
                Text("+\(wellness.today())").foregroundStyle(.white.opacity(0.8))
            }
            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: WidgetMetrics.height)
        .widgetSurface(tint: JeroxInk.amber)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(wellness.level), \(wellness.streak()) days in a row, \(wellness.today()) points today")
        .help("Points for water, posture, eyes and breathing. The flame counts days in a row.")
    }
}

/// The day as 24 dots, one per hour.
struct DayTile: View {
    var body: some View {
        TimelineView(.everyMinute) { time in
            let start = Calendar.current.startOfDay(for: time.date)
            let passed = min(1, time.date.timeIntervalSince(start) / 86_400)
            VStack(alignment: .leading, spacing: 7) {
                Text("\(Int(((1 - passed) * 100).rounded()))% left")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(6), spacing: 3.6), count: 8), alignment: .leading, spacing: 3.6) {
                    ForEach(0..<24, id: \.self) { hour in
                        let now = Int(passed * 24)
                        Circle().fill(hour < now ? JeroxInk.coral : hour == now ? .white : .white.opacity(0.18)).frame(width: 6, height: 6)
                    }
                }
                .frame(width: 74)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: WidgetMetrics.height)
            .widgetSurface(tint: JeroxInk.coral)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Int(((1 - passed) * 100).rounded())) percent of the day left")
        }
    }
}
