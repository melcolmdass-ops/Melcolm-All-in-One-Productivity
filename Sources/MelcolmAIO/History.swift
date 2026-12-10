import Combine
import SwiftUI

/// Volume and battery over the last hour, one sample a minute (kept in memory only).
final class History: ObservableObject {
    static let shared = History()
    @Published var volume: [Double] = []
    @Published var battery: [Double] = []
    private var timer: Timer?
    func start(sound: SoundModel, system: SystemModel) {
        guard timer == nil else { return }
        func sample() {
            volume.append(sound.muted ? 0 : sound.volume)
            if let b = system.battery { battery.append(Double(b) / 100) }
            if volume.count > 60 { volume.removeFirst(volume.count - 60) }
            if battery.count > 60 { battery.removeFirst(battery.count - 60) }
        }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard self != nil else { return }
            sample()
        }
    }
}

/// A tiny line chart of values from 0 to 1.
struct Sparkline: View {
    let values: [Double]; let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased()).font(.system(size: 9, weight: .bold)).kerning(0.8).foregroundStyle(.white.opacity(0.45))
            GeometryReader { g in
                Path { p in
                    guard values.count > 1 else { return }
                    for (i, v) in values.enumerated() {
                        let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(values.count - 1), y: g.size.height * (1 - CGFloat(min(1, max(0, v)))))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }.stroke(accent, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.05)))
        }
    }
}

/// Sound and battery history, shown under the Sound and Batteries pages.
struct HistoryCharts: View {
    @ObservedObject var history = History.shared
    let showVolume: Bool
    var body: some View {
        if (showVolume ? history.volume : history.battery).count > 1 {
            Sparkline(values: showVolume ? history.volume : history.battery, label: showVolume ? "Volume, last hour" : "Battery, last hour")
        }
    }
}
