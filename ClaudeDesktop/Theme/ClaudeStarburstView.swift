import SwiftUI

/// Exact 1:1 vector geometry from the user-provided `claude.svg` (`viewBox="0 0 1024 1024"`, `#D97757`).
struct ClaudeStarburstShape: Shape {
    private static let svgPathData = """
    M229.0688 665.4464l183.1424-102.7072 3.1232-8.9088-3.1232-4.9664h-8.9088l-30.6688-1.8432-104.704-2.816-90.7776-3.7888-87.9104-4.7104-22.1696-4.7104-20.7872-27.3408 2.1504-13.6704 18.6368-12.4416 26.624 2.304 58.9824 3.9936 88.3712 6.144 64.1024 3.7888 95.0272 9.8816h15.104l2.1504-6.0928-5.2224-3.7888-3.9936-3.7888-91.4944-61.952-99.0208-65.4848-51.8144-37.7344-28.1088-19.0464-14.1312-17.92-6.144-39.1168 25.4464-28.0064 34.2016 2.304 8.7552 2.3552 34.6624 26.624 74.0352 57.2928L391.2704 380.416l14.1824 11.776 5.632-3.9936 0.7168-2.816-6.3488-10.6496-52.5824-94.9248-56.1152-96.6144-24.9856-40.0384-6.6048-24.0128c-2.5088-9.216-3.8912-18.7392-4.0448-28.2624l29.0304-39.3216 16.0256-5.2224 38.656 5.2224 16.2816 14.1312 24.064 54.8864 38.8608 86.4768L484.352 324.608l17.7152 34.8672 9.4208 32.3072 3.5328 9.8816h6.144v-5.6832l4.9664-66.2016 9.216-81.3056 8.9088-104.5504 3.1232-29.4912 14.592-35.328 28.9792-19.0976 22.6816 10.8544 18.6368 26.5728-2.6112 17.2032-11.1104 71.8336-21.7088 112.64-14.1312 75.3664h8.2432l9.4208-9.3696 38.1952-50.688 64.1024-80.0768 28.3136-31.7952 32.9728-35.072 21.248-16.7424h40.0896l29.4912 43.8272-13.2096 45.2608-41.2672 52.2752-34.2016 44.288-49.0496 65.9456-30.6688 52.7872 2.816 4.2496 7.2704-0.768 110.7968-23.5008 59.8528-10.8544 71.424-12.2368 32.3072 15.0528 3.5328 15.3088-12.7488 31.3344-76.3904 18.8416-89.6 17.92-133.4272 31.5392-1.6384 1.1776 1.8944 2.3552 60.1088 5.6832 25.7024 1.3824h62.9248l117.1968 8.7552 30.6688 20.2752 18.3808 24.7808-3.072 18.8416-47.1552 24.064-63.6416-15.104-148.5824-35.328-50.8928-12.7488h-7.0656v4.2496l42.3936 41.4208 77.824 70.2464 97.3312 90.4192 4.9152 22.4256-12.4928 17.664-13.2096-1.8944-85.5552-64.3072-33.024-28.9792-74.752-62.8736h-4.9664v6.6048l17.2032 25.1904 90.9824 136.6016 4.7104 41.8816-6.6048 13.7216-23.6032 8.2432-25.9072-4.7104-53.2992-74.7008-54.8864-84.0704-44.3392-75.4176-5.4272 3.1232-26.1632 281.4976-12.2368 14.336-28.2624 10.8544-23.552-17.8688-12.4928-28.9792 12.4928-57.2928 15.104-74.6496 12.2368-59.392 11.1104-73.728 6.6048-24.5248-0.4608-1.6384-5.4272 0.7168-55.6544 76.3392-84.5824 114.2784-66.9696 71.5776-16.0768 6.3488-27.8016-14.336 2.6112-25.7024 15.5648-22.8352 92.672-117.8112 55.8592-73.0112 36.096-42.1376-0.256-6.144h-2.1504l-246.1184 159.6928-43.8272 5.6832-18.8928-17.7152 2.3552-28.928 8.96-9.4208 74.0352-50.8928-0.256 0.256z
    """

    private nonisolated(unsafe) static let cachedUnitPath: CGPath = buildNormalizedPath(svgPathData, viewBoxSize: 1024.0)

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let dx = rect.minX + (rect.width - side) * 0.5
        let dy = rect.minY + (rect.height - side) * 0.5
        var transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: side, y: side)
        guard let scaled = Self.cachedUnitPath.copy(using: &transform) else {
            return Path()
        }
        return Path(scaled)
    }

    private static func buildNormalizedPath(_ d: String, viewBoxSize: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let chars = Array(d.utf8)
        let count = chars.count
        var i = 0

        func skipSeparators() {
            while i < count {
                let c = chars[i]
                if c == 32 || c == 9 || c == 10 || c == 13 || c == 44 {
                    i += 1
                } else {
                    break
                }
            }
        }

        func isCommand(_ c: UInt8) -> Bool {
            (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
        }

        func readNumber() -> CGFloat? {
            skipSeparators()
            guard i < count else { return nil }
            let start = i
            if chars[i] == 43 || chars[i] == 45 {
                i += 1
            }
            var hasDigits = false
            while i < count && chars[i] >= 48 && chars[i] <= 57 {
                hasDigits = true
                i += 1
            }
            if i < count && chars[i] == 46 {
                i += 1
                while i < count && chars[i] >= 48 && chars[i] <= 57 {
                    hasDigits = true
                    i += 1
                }
            }
            guard hasDigits else {
                i = start
                return nil
            }
            let str = String(decoding: chars[start..<i], as: UTF8.self)
            return Double(str).map { CGFloat($0) / viewBoxSize }
        }

        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var cmd: UInt8 = 0

        while i < count {
            skipSeparators()
            guard i < count else { break }

            if isCommand(chars[i]) {
                cmd = chars[i]
                i += 1
            }

            switch cmd {
            case 77: // M
                guard let x = readNumber(), let y = readNumber() else { break }
                current = CGPoint(x: x, y: y)
                subpathStart = current
                path.move(to: current)
                cmd = 76
            case 109: // m
                guard let dx = readNumber(), let dy = readNumber() else { break }
                current = CGPoint(x: current.x + dx, y: current.y + dy)
                subpathStart = current
                path.move(to: current)
                cmd = 108
            case 76: // L
                guard let x = readNumber(), let y = readNumber() else { break }
                current = CGPoint(x: x, y: y)
                path.addLine(to: current)
            case 108: // l
                guard let dx = readNumber(), let dy = readNumber() else { break }
                current = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addLine(to: current)
            case 72: // H
                guard let x = readNumber() else { break }
                current = CGPoint(x: x, y: current.y)
                path.addLine(to: current)
            case 104: // h
                guard let dx = readNumber() else { break }
                current = CGPoint(x: current.x + dx, y: current.y)
                path.addLine(to: current)
            case 86: // V
                guard let y = readNumber() else { break }
                current = CGPoint(x: current.x, y: y)
                path.addLine(to: current)
            case 118: // v
                guard let dy = readNumber() else { break }
                current = CGPoint(x: current.x, y: current.y + dy)
                path.addLine(to: current)
            case 67: // C
                guard let x1 = readNumber(), let y1 = readNumber(),
                      let x2 = readNumber(), let y2 = readNumber(),
                      let x = readNumber(), let y = readNumber() else { break }
                let dest = CGPoint(x: x, y: y)
                path.addCurve(to: dest, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
                current = dest
            case 99: // c
                guard let dx1 = readNumber(), let dy1 = readNumber(),
                      let dx2 = readNumber(), let dy2 = readNumber(),
                      let dx = readNumber(), let dy = readNumber() else { break }
                let c1 = CGPoint(x: current.x + dx1, y: current.y + dy1)
                let c2 = CGPoint(x: current.x + dx2, y: current.y + dy2)
                let dest = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addCurve(to: dest, control1: c1, control2: c2)
                current = dest
            case 90, 122: // Z / z
                path.closeSubpath()
                current = subpathStart
                cmd = 0
            default:
                i += 1
            }
        }

        return path
    }
}

/// Organic Claude thinking animation that fluidly morphs between petal, clover, sparkle,
/// flower, and 12-spoke starburst silhouettes rather than mechanically spinning.
struct ClaudeMorphingThinkingView: View {
    var size: CGFloat = 18
    var color: Color = Color(hex: "#D97757")

    private static let sampleCount = 96
    private static let stageDuration: Double = 1.05
    private static let stageCount = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                let side = min(canvasSize.width, canvasSize.height)
                let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                let path = Self.morphingPath(at: elapsed, center: center, diameter: side)
                context.fill(path, with: .color(color))
            }
        }
        .frame(width: size, height: size)
    }

    /// Computes a smoothly closed organic petal/starburst path at timestamp `t`.
    static func morphingPath(at t: Double, center: CGPoint, diameter: CGFloat) -> Path {
        let cycle = stageDuration * Double(stageCount)
        let modTime = t.truncatingRemainder(dividingBy: cycle)
        let normalized = (modTime < 0 ? modTime + cycle : modTime) / stageDuration

        let stageA = Int(floor(normalized)) % stageCount
        let stageB = (stageA + 1) % stageCount
        let localFrac = normalized - floor(normalized)

        // Hold briefly on each distinct silhouette (first 22%), then smoothly ease-morph into the next
        let rawMorph = max(0.0, min(1.0, (localFrac - 0.22) / 0.78))
        let u = smoothstepQuintic(rawMorph)

        // Subtle organic phase twist during transitions (gentle sway, never mechanical wheel spinning)
        let twistA = stageAngleOffset(stageA)
        let twistB = stageAngleOffset(stageB)
        let phaseAngle = twistA + (twistB - twistA) * u

        // Subtle breathing scale accent at mid-morph
        let breathe = 1.0 - 0.05 * sin(u * .pi)
        let radiusScale = diameter * 0.5 * breathe

        var points: [CGPoint] = []
        points.reserveCapacity(sampleCount)

        for k in 0..<sampleCount {
            let theta = (Double(k) / Double(sampleCount)) * (2.0 * .pi)
            let rA = radialProfile(stage: stageA, theta: theta)
            let rB = radialProfile(stage: stageB, theta: theta)
            let r = (rA + (rB - rA) * u) * radiusScale

            let angle = theta + phaseAngle
            let px = center.x + CGFloat(cos(angle)) * r
            let py = center.y + CGFloat(sin(angle)) * r
            points.append(CGPoint(x: px, y: py))
        }

        // Smooth closed quadratic midpoint spline
        var path = Path()
        guard points.count >= 3 else { return path }
        let last = points[points.count - 1]
        let first = points[0]
        let startMid = CGPoint(x: (last.x + first.x) * 0.5, y: (last.y + first.y) * 0.5)
        path.move(to: startMid)

        for idx in 0..<points.count {
            let curr = points[idx]
            let next = points[(idx + 1) % points.count]
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: curr)
        }
        path.closeSubpath()
        return path
    }

    /// Five distinct iconic Claude organic shapes sampled in polar coordinates (unit radius ~0.95).
    private static func radialProfile(stage: Int, theta: Double) -> Double {
        switch stage {
        case 0:
            // 12-spoke organic Claude starburst (mirrors claude.svg silhouette)
            let spoke = pow(0.5 + 0.5 * cos(12.0 * theta), 2.35)
            let organicMod = 0.90 + 0.10 * sin(3.0 * theta + 0.7) * cos(2.0 * theta)
            return (0.28 + 0.68 * spoke) * organicMod
        case 1:
            // Crisp 4-point concave sparkle / diamond star (✦)
            let lobe = pow(abs(cos(2.0 * theta)), 2.5)
            return 0.24 + 0.72 * lobe
        case 2:
            // Blooming 6-petal warm organic flower (✿)
            let petal = pow(0.5 + 0.5 * cos(6.0 * theta), 0.68)
            return 0.38 + 0.55 * petal
        case 3:
            // Radiant 8-ray alternating starburst (✳)
            let primary = pow(0.5 + 0.5 * cos(8.0 * theta), 2.15)
            let alt = 0.86 + 0.14 * cos(4.0 * theta)
            return (0.26 + 0.70 * primary) * alt
        default:
            // Soft 4-leaf organic clover blossom (❀)
            let clover = pow(0.5 + 0.5 * cos(4.0 * theta + .pi / 4.0), 0.72)
            return 0.32 + 0.61 * clover
        }
    }

    private static func stageAngleOffset(_ stage: Int) -> Double {
        switch stage {
        case 0: return 0.0
        case 1: return .pi / 8.0
        case 2: return .pi / 6.0
        case 3: return .pi / 12.0
        default: return -.pi / 16.0
        }
    }

    private static func smoothstepQuintic(_ x: Double) -> Double {
        let clamped = max(0.0, min(1.0, x))
        return clamped * clamped * clamped * (clamped * (clamped * 6.0 - 15.0) + 10.0)
    }
}

/// Renders the exact static `claude.svg` icon by default, and switches to Claude's organic
/// petal/flower/starburst morphing animation ONLY when `isAnimating == true` (during thinking/generating).
struct ClaudeStarburstView: View {
    var size: CGFloat = 22
    var color: Color = Color(hex: "#D97757")
    var isAnimating: Bool = false

    var body: some View {
        Group {
            if isAnimating {
                ClaudeMorphingThinkingView(size: size, color: color)
            } else {
                ClaudeStarburstShape()
                    .fill(color)
                    .frame(width: size, height: size)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isAnimating)
    }
}
