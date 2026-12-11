//
//  PrintProgressViews.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 11.12.26.
//

import SwiftUI

/// The printed object, growing from the bottom with the progress: the part that is printed already is in color,
/// the rest is a grey ghost. A print that ended early shows only what is left on the bed.
@available(iOS 16.1, *)
struct GrowingPrintView: View {
    let image: Image
    let progress: Double
    let color: Color
    let size: CGFloat
    var cornerRadius: CGFloat = 16
    /// The line at the height that is printed right now
    var showsLayerLine = true
    /// For prints that are no longer running or whose state is not known
    var desaturated = false
    /// Cancelled or failed: no ghost, and a dashed line where it stopped
    var ended = false
    var dark = true

    var body: some View {
        let progress = min(max(progress, 0), 1)
        let printed = size * progress
        let inset = (size * 0.07).rounded()

        ZStack(alignment: .bottom) {
            dark ? Color.white.opacity(0.1) : Color.black.opacity(0.06)

            if !ended {
                object(inset: inset)
                    .grayscale(1)
                    .opacity(dark ? 0.35 : 0.28)
            }

            ZStack {
                if progress < 1 && !ended {
                    color.opacity(dark ? 0.16 : 0.1)
                }
                object(inset: inset)
                    .grayscale(desaturated || ended ? 1 : 0)
            }
            .frame(width: size, height: size)
            .mask(alignment: .bottom) {
                Rectangle().frame(height: printed)
            }

            if showsLayerLine && progress > 0 && progress < 1 {
                if ended {
                    Line()
                        .stroke(mutedColor(dark: dark), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .frame(height: 2)
                        .padding(.horizontal, size * 0.11)
                        .offset(y: -printed + 1)
                } else {
                    Rectangle()
                        .fill(color)
                        .frame(height: 2)
                        .offset(y: -printed + 1)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private func object(inset: CGFloat) -> some View {
        image
            .resizable()
            .scaledToFit()
            .padding(inset)
            .frame(width: size, height: size)
    }
}

/// A zigzag line like the infill of a slicer's preview. Its length is the whole print.
@available(iOS 16.1, *)
struct ToolpathShape: Shape {
    /// Room above the line, e.g. for the nozzle
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0
    var sideInset: CGFloat = 0
    /// Distance between two lines
    var step: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addLines(points(in: rect))
        }
    }

    func points(in rect: CGRect) -> [CGPoint] {
        let top = rect.minY + topInset
        let bottom = rect.maxY - bottomInset
        let maxX = rect.maxX - sideInset
        var x = rect.minX + sideInset
        var up = false
        var points = [CGPoint(x: x, y: top)]

        while true {
            points.append(CGPoint(x: x, y: up ? top : bottom))
            if x + step > maxX { break }
            x += step
            points.append(CGPoint(x: x, y: up ? top : bottom))
            up.toggle()
        }
        return points
    }

    /// Where the line ends at this progress
    func point(at progress: Double, in rect: CGRect) -> CGPoint {
        let points = points(in: rect)
        let lengths = zip(points, points.dropFirst()).map { abs($1.x - $0.x) + abs($1.y - $0.y) }
        var left = lengths.reduce(0, +) * min(max(progress, 0), 1)

        for (index, length) in lengths.enumerated() {
            if left <= length, length > 0 {
                let fraction = left / length
                let from = points[index], to = points[index + 1]
                return CGPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction)
            }
            left -= length
        }
        return points.last ?? .zero
    }
}

/// A horizontal line through the middle of its frame
@available(iOS 16.1, *)
struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// The hotend: cooling fins, heater block and nozzle. Its tip is at the bottom center, drawn for 17x21.
@available(iOS 16.1, *)
struct NozzleShape: Shape {
    static let size = CGSize(width: 17, height: 21)

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / Self.size.width, sy = rect.height / Self.size.height
        // Designed around the tip at (0, 0), upwards
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x + 8.5) * sx, y: rect.minY + (y + 21) * sy)
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
            Path(roundedRect: CGRect(origin: p(x, y), size: CGSize(width: w * sx, height: h * sy)), cornerRadius: r * min(sx, sy))
        }

        var path = Path()
        path.addPath(box(-6, -21, 12, 2.2, 1))
        path.addPath(box(-6, -17.6, 12, 2.2, 1))
        path.addPath(box(-8.5, -14, 17, 7.5, 2))
        path.addLines([p(-3.6, -6.5), p(3.6, -6.5), p(1.1, -1), p(-1.1, -1)])
        path.closeSubpath()
        return path
    }
}

/// The toolpath, drawn up to the progress, optionally with the nozzle that draws it.
/// A print that ended early shows the rest dotted, with a mark where it stopped.
@available(iOS 16.1, *)
struct ToolpathView: View {
    let progress: Double
    let color: Color
    var trackColor: Color = .white.opacity(0.2)
    var shape = ToolpathShape(topInset: 20, bottomInset: 4, sideInset: 9, step: 9)
    var lineWidth: CGFloat = 5
    var showsNozzle = true
    var nozzleColor: Color = .white
    /// Cancelled or failed
    var ended = false
    /// The dotted rest of an ended print
    var dotColor: Color = .gray
    /// Radius of the mark where an ended print stopped, nil for none
    var endMarkRadius: CGFloat? = 5

    var body: some View {
        let progress = min(max(progress, 0), 1)

        ZStack {
            if ended {
                shape
                    .trim(from: progress, to: 1)
                    .stroke(dotColor, style: StrokeStyle(lineWidth: lineWidth * 0.5, lineCap: .round, lineJoin: .round, dash: [0.1, lineWidth * 1.2]))
            } else {
                shape
                    .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth * 0.6, lineCap: .round, lineJoin: .round))
            }
            shape
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))

            GeometryReader { geometry in
                let tip = shape.point(at: progress, in: CGRect(origin: .zero, size: geometry.size))
                // The cut-outs show the background around the marks, whatever it is (glass, island, dark card)
                if ended, let radius = endMarkRadius {
                    Circle()
                        .frame(width: radius * 2 + 2.5, height: radius * 2 + 2.5)
                        .blendMode(.destinationOut)
                        .position(tip)
                    Circle()
                        .stroke(color, lineWidth: 2.5)
                        .frame(width: radius * 2, height: radius * 2)
                        .position(tip)
                } else if showsNozzle && !ended {
                    let size = NozzleShape.size
                    let center = CGPoint(x: tip.x, y: tip.y - size.height / 2)
                    NozzleShape()
                        .stroke(style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                        .frame(width: size.width, height: size.height)
                        .blendMode(.destinationOut)
                        .position(center)
                    NozzleShape()
                        .fill(nozzleColor)
                        .frame(width: size.width, height: size.height)
                        .position(center)
                }
            }
        }
        .compositingGroup()
    }
}

/// The state of a print that is not running, in a small circle at the corner of the print's picture.
@available(iOS 16.1, *)
struct PrintStateBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22
    var dark = true

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .heavy))
                    .foregroundStyle(dark ? Color.black : Color.white)
            }
    }
}

@available(iOS 17.0, *)
#Preview("Progress parts", traits: .sizeThatFitsLayout) {
    VStack(spacing: 16) {
        HStack(spacing: 16) {
            GrowingPrintView(image: Image("mr_logo"), progress: 0.62, color: .cyan, size: 72)
            GrowingPrintView(image: Image("mr_logo"), progress: 0.45, color: .yellow, size: 72)
                .overlay(alignment: .bottomTrailing) {
                    PrintStateBadge(symbol: "pause.fill", color: .yellow).offset(x: 6, y: 6)
                }
            GrowingPrintView(image: Image("mr_logo"), progress: 1, color: .green, size: 72)
        }
        ToolpathView(progress: 0.62, color: .cyan)
            .frame(width: 343, height: 40)
        ToolpathView(progress: 0.45, color: .yellow, nozzleColor: .yellow)
            .frame(width: 343, height: 40)
        HStack(spacing: 16) {
            GrowingPrintView(image: Image("mr_logo"), progress: 0.45, color: .red, size: 72, ended: true)
            GrowingPrintView(image: Image("mr_logo"), progress: 0.45, color: .gray, size: 72, ended: true)
        }
        ToolpathView(progress: 0.45, color: .red, ended: true)
            .frame(width: 343, height: 40)
    }
    .padding()
    .background(Color.black)
}
