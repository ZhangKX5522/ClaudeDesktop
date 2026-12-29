import SwiftUI
import CoreGraphics

/// Full SVG 1.1 path parser supporting M/m, L/l, H/h, V/v, C/c, S/s, Q/q, T/t, A/a, Z/z,
/// adjacent decimals (`.5.5`), signed sequences (`1-2`), and compact elliptical arc flags (`01`).
enum SVGPathParser {
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        let bytes = Array(d.utf8)
        let count = bytes.count
        var i = 0

        func skipSeparators() {
            while i < count {
                let c = bytes[i]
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

        func readFlag() -> Bool? {
            skipSeparators()
            guard i < count else { return nil }
            let c = bytes[i]
            if c == 48 { i += 1; return false } // '0'
            if c == 49 { i += 1; return true }  // '1'
            return nil
        }

        func readNumber() -> CGFloat? {
            skipSeparators()
            guard i < count else { return nil }
            let start = i

            if bytes[i] == 43 || bytes[i] == 45 { // + or -
                i += 1
            }
            var hasDigits = false
            while i < count && bytes[i] >= 48 && bytes[i] <= 57 {
                hasDigits = true
                i += 1
            }
            if i < count && bytes[i] == 46 { // .
                i += 1
                while i < count && bytes[i] >= 48 && bytes[i] <= 57 {
                    hasDigits = true
                    i += 1
                }
            }
            if hasDigits && i < count && (bytes[i] == 101 || bytes[i] == 69) { // e or E
                let expPos = i
                i += 1
                if i < count && (bytes[i] == 43 || bytes[i] == 45) {
                    i += 1
                }
                var hasExpDigits = false
                while i < count && bytes[i] >= 48 && bytes[i] <= 57 {
                    hasExpDigits = true
                    i += 1
                }
                if !hasExpDigits {
                    i = expPos
                }
            }

            guard hasDigits else {
                i = start
                return nil
            }
            let str = String(decoding: bytes[start..<i], as: UTF8.self)
            return Double(str).map { CGFloat($0) }
        }

        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?
        var cmd: UInt8 = 0

        while i < count {
            skipSeparators()
            guard i < count else { break }

            if isCommand(bytes[i]) {
                cmd = bytes[i]
                i += 1
            } else if cmd == 0 {
                break
            }

            switch cmd {
            case 77: // M
                guard let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                current = CGPoint(x: x, y: y)
                subpathStart = current
                path.move(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
                cmd = 76 // Subsequent coordinate pairs are implicit L
            case 109: // m
                guard let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                current = CGPoint(x: current.x + dx, y: current.y + dy)
                subpathStart = current
                path.move(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
                cmd = 108 // Subsequent coordinate pairs are implicit l
            case 76: // L
                guard let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                current = CGPoint(x: x, y: y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 108: // l
                guard let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                current = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 72: // H
                guard let x = readNumber() else { cmd = 0; break }
                current = CGPoint(x: x, y: current.y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 104: // h
                guard let dx = readNumber() else { cmd = 0; break }
                current = CGPoint(x: current.x + dx, y: current.y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 86: // V
                guard let y = readNumber() else { cmd = 0; break }
                current = CGPoint(x: current.x, y: y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 118: // v
                guard let dy = readNumber() else { cmd = 0; break }
                current = CGPoint(x: current.x, y: current.y + dy)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil
            case 67: // C
                guard let x1 = readNumber(), let y1 = readNumber(),
                      let x2 = readNumber(), let y2 = readNumber(),
                      let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                let c1 = CGPoint(x: x1, y: y1)
                let c2 = CGPoint(x: x2, y: y2)
                let dest = CGPoint(x: x, y: y)
                path.addCurve(to: dest, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = dest
            case 99: // c
                guard let dx1 = readNumber(), let dy1 = readNumber(),
                      let dx2 = readNumber(), let dy2 = readNumber(),
                      let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                let c1 = CGPoint(x: current.x + dx1, y: current.y + dy1)
                let c2 = CGPoint(x: current.x + dx2, y: current.y + dy2)
                let dest = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addCurve(to: dest, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = dest
            case 83: // S (smooth cubic, absolute)
                guard let x2 = readNumber(), let y2 = readNumber(),
                      let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                let c1 = reflectedPoint(lastCubicControl, around: current)
                let c2 = CGPoint(x: x2, y: y2)
                let dest = CGPoint(x: x, y: y)
                path.addCurve(to: dest, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = dest
            case 115: // s (smooth cubic, relative)
                guard let dx2 = readNumber(), let dy2 = readNumber(),
                      let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                let c1 = reflectedPoint(lastCubicControl, around: current)
                let c2 = CGPoint(x: current.x + dx2, y: current.y + dy2)
                let dest = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addCurve(to: dest, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = dest
            case 81: // Q (quadratic, absolute)
                guard let x1 = readNumber(), let y1 = readNumber(),
                      let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                let cp = CGPoint(x: x1, y: y1)
                let dest = CGPoint(x: x, y: y)
                path.addQuadCurve(to: dest, control: cp)
                lastQuadControl = cp
                lastCubicControl = nil
                current = dest
            case 113: // q (quadratic, relative)
                guard let dx1 = readNumber(), let dy1 = readNumber(),
                      let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                let cp = CGPoint(x: current.x + dx1, y: current.y + dy1)
                let dest = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addQuadCurve(to: dest, control: cp)
                lastQuadControl = cp
                lastCubicControl = nil
                current = dest
            case 84: // T (smooth quadratic, absolute)
                guard let x = readNumber(), let y = readNumber() else { cmd = 0; break }
                let cp = reflectedPoint(lastQuadControl, around: current)
                let dest = CGPoint(x: x, y: y)
                path.addQuadCurve(to: dest, control: cp)
                lastQuadControl = cp
                lastCubicControl = nil
                current = dest
            case 116: // t (smooth quadratic, relative)
                guard let dx = readNumber(), let dy = readNumber() else { cmd = 0; break }
                let cp = reflectedPoint(lastQuadControl, around: current)
                let dest = CGPoint(x: current.x + dx, y: current.y + dy)
                path.addQuadCurve(to: dest, control: cp)
                lastQuadControl = cp
                lastCubicControl = nil
                current = dest
            case 65, 97: // A / a (SVG elliptical arc)
                guard let rx = readNumber(), let ry = readNumber(),
                      let xAxisRotation = readNumber(),
                      let largeArc = readFlag(), let sweep = readFlag(),
                      let ex = readNumber(), let ey = readNumber() else { cmd = 0; break }
                let dest = (cmd == 65) ? CGPoint(x: ex, y: ey) : CGPoint(x: current.x + ex, y: current.y + ey)
                addSVGArc(
                    to: path,
                    from: current,
                    to: dest,
                    rx: abs(rx),
                    ry: abs(ry),
                    xAxisRotationDeg: xAxisRotation,
                    largeArc: largeArc,
                    sweep: sweep
                )
                lastCubicControl = nil
                lastQuadControl = nil
                current = dest
            case 90, 122: // Z / z
                path.closeSubpath()
                current = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil
                cmd = 0
            default:
                cmd = 0
                i += 1
            }
        }

        return path.copy() ?? path
    }

    private static func reflectedPoint(_ previous: CGPoint?, around center: CGPoint) -> CGPoint {
        guard let prev = previous else { return center }
        return CGPoint(x: 2 * center.x - prev.x, y: 2 * center.y - prev.y)
    }

    /// W3C SVG 1.1 F.6.5–F.6.6 endpoint-to-center elliptical arc conversion into exact cubic Bézier segments.
    private static func addSVGArc(
        to path: CGMutablePath,
        from p1: CGPoint,
        to p2: CGPoint,
        rx rxIn: CGFloat,
        ry ryIn: CGFloat,
        xAxisRotationDeg: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        if p1 == p2 { return }
        if rxIn < 1e-6 || ryIn < 1e-6 {
            path.addLine(to: p2)
            return
        }

        let phi = Double(xAxisRotationDeg) * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)

        let dx2 = Double(p1.x - p2.x) * 0.5
        let dy2 = Double(p1.y - p2.y) * 0.5
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        var rx = Double(rxIn)
        var ry = Double(ryIn)
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1.0 {
            let scale = sqrt(lambda)
            rx *= scale
            ry *= scale
        }

        let rxSq = rx * rx
        let rySq = ry * ry
        let x1pSq = x1p * x1p
        let y1pSq = y1p * y1p

        let num = max(0.0, rxSq * rySq - rxSq * y1pSq - rySq * x1pSq)
        let den = rxSq * y1pSq + rySq * x1pSq
        let factor = (largeArc == sweep ? -1.0 : 1.0) * (den > 1e-12 ? sqrt(num / den) : 0.0)
        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + Double(p1.x + p2.x) * 0.5
        let cy = sinPhi * cxp + cosPhi * cyp + Double(p1.y + p2.y) * 0.5

        func vecAngle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let dot = ux * vx + uy * vy
            let len = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            let ratio = max(-1.0, min(1.0, len > 1e-12 ? dot / len : 1.0))
            let sign = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
            return sign * acos(ratio)
        }

        let ux = (x1p - cxp) / rx
        let uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx
        let vy = (-y1p - cyp) / ry

        let theta1 = vecAngle(1.0, 0.0, ux, uy)
        var dTheta = vecAngle(ux, uy, vx, vy)
        if !sweep && dTheta > 0 {
            dTheta -= 2.0 * .pi
        } else if sweep && dTheta < 0 {
            dTheta += 2.0 * .pi
        }

        let segments = max(1, Int(ceil(abs(dTheta) / (.pi / 2.0))))
        let delta = dTheta / Double(segments)
        let alpha = (4.0 / 3.0) * tan(delta / 4.0)

        for seg in 0..<segments {
            let a1 = theta1 + Double(seg) * delta
            let a2 = a1 + delta

            let cos1 = cos(a1), sin1 = sin(a1)
            let cos2 = cos(a2), sin2 = sin(a2)

            let e1x = cos1, e1y = sin1
            let e2x = cos2, e2y = sin2

            let q1x = e1x - alpha * sin1
            let q1y = e1y + alpha * cos1
            let q2x = e2x + alpha * sin2
            let q2y = e2y - alpha * cos2

            func mapPt(_ px: Double, _ py: Double) -> CGPoint {
                let sx = rx * px
                let sy = ry * py
                return CGPoint(
                    x: CGFloat(cosPhi * sx - sinPhi * sy + cx),
                    y: CGFloat(sinPhi * sx + cosPhi * sy + cy)
                )
            }

            let cp1 = mapPt(q1x, q1y)
            let cp2 = mapPt(q2x, q2y)
            let endPt = (seg == segments - 1) ? p2 : mapPt(e2x, e2y)
            path.addCurve(to: endPt, control1: cp1, control2: cp2)
        }
    }
}
