import SwiftUI

/// Building blocks shared by the notch dashboard and the Widget Gallery, so a gallery
/// preview is the same view the notch shows.
enum WidgetMetrics {
    static let height: CGFloat = 84
    static let radius: CGFloat = 18
}

extension View {
    /// Soft glass tile. Painted rather than `.glassEffect`, because real glass is unstable inside the
    /// animated notch panel and glass must not be stacked on the gallery's own glass window.
    func widgetSurface(tint: Color? = nil, radius: CGFloat = WidgetMetrics.radius) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(LinearGradient(
                colors: [.white.opacity(0.11), .white.opacity(0.045)],
                startPoint: .top, endPoint: .bottom
            ))
            if let tint {
                shape.fill(LinearGradient(
                    colors: [tint.opacity(0.05), tint.opacity(0.17)],
                    startPoint: .top, endPoint: .bottom
                ))
            }
        }
        .overlay {
            shape.strokeBorder(LinearGradient(
                colors: [.white.opacity(0.26), .white.opacity(0.05), .white.opacity(0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ), lineWidth: 0.7)
        }
    }
}

/// Press feedback for anything tappable on glass.
struct WidgetPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// Thin capsule progress bar.
struct WidgetProgressBar: View {
    var fraction: Double
    var tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.13))
                Capsule().fill(tint)
                    .frame(width: max(4, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 4)
    }
}

/// One system reading, as a number with a graph or as a ring.
struct WidgetMeterTile: View {
    var icon: String
    var label: String
    var value: String
    var fraction: Double
    var tint: Color
    var style: NookStatsStyle
    var history: [Double]? = nil

    var body: some View {
        Group {
            if style == .ring { ring } else { graph }
        }
        .frame(maxWidth: .infinity)
        .frame(height: WidgetMetrics.height)
        .widgetSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value)")
    }

    private var caption: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 9, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var graph: some View {
        VStack(alignment: .leading, spacing: 2) {
            caption
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let history {
                SparklineView(values: history, color: tint).frame(height: 22)
            } else {
                WidgetProgressBar(fraction: fraction, tint: tint).padding(.bottom, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }

    private var ring: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: min(1, max(0.03, fraction)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)
            caption
        }
        .padding(.horizontal, 6)
    }
}

struct WidgetNetworkTile: View {
    var icon: String
    var name: String
    var speed: String
    var tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            Spacer(minLength: 0)
            Text(speed)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
            Text(name)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .frame(height: WidgetMetrics.height)
        .widgetSurface()
    }
}

/// Symbol, reading and caption: the one-tap widgets (water, plant, keep awake).
struct WidgetGlyphTile: View {
    var symbol: String
    var title: String
    var caption: String
    var tint: Color
    var active = true
    var progress: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(active ? tint : .white.opacity(0.5))
                .frame(height: 20)
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
            if let progress {
                WidgetProgressBar(fraction: progress, tint: tint).padding(.vertical, 3)
            } else {
                Text(caption)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .frame(height: WidgetMetrics.height)
        .widgetSurface(tint: active ? tint : nil)
    }
}

struct WidgetClockTile: View {
    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(spacing: 1) {
                Text(ctx.date.formatted(.dateTime.weekday(.wide)))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(JeroxInk.coral)
                Text(ctx.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: 25, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Text(ctx.date.formatted(.dateTime.day().month(.abbreviated)))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(8)
            .frame(maxWidth: .infinity)
            .frame(height: WidgetMetrics.height)
            .widgetSurface()
        }
    }
}

struct WidgetEventTile: View {
    var title: String?
    var time: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(Date().formatted(.dateTime.weekday(.abbreviated)))
                    .foregroundStyle(JeroxInk.coral)
                Text(Date().formatted(.dateTime.day()))
                    .foregroundStyle(.white)
            }
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            Spacer(minLength: 0)
            if let title {
                HStack(spacing: 7) {
                    Capsule().fill(JeroxInk.coral).frame(width: 2.5)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Text(time)
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No events")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .frame(height: WidgetMetrics.height)
        .widgetSurface()
    }
}

/// Capsule segmented control with a sliding selection.
struct GlassSegments<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(value: Value, title: String)]
    var compact = false
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                        selection = option.value
                    }
                } label: {
                    Text(option.title)
                        .font(.system(size: compact ? 11 : 12, weight: .medium))
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.65))
                        .fixedSize()
                        .padding(.horizontal, compact ? 10 : 13)
                        .frame(height: compact ? 22 : 26)
                        .background {
                            if selected {
                                Capsule().fill(.white.opacity(0.2))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
                                    .matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.09), lineWidth: 0.6))
    }
}

/// Text capsule button. `prominent` is reserved for the single main action on screen.
struct GlassCapsuleButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 30)
            // Darker than the accent so white text stays legible (DESIGN.md, Button Blue).
            .background(prominent ? Color(red: 0, green: 0.41, blue: 0.84) : .white.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
    }
}
