//
//  PrintProgressViews.swift
//  MobilrakerLiveActivityExtension
//
//  Created by Patrick Schmidt on 11.12.26.
//

import SwiftUI

/// The printed object, growing from the bottom with the progress: the part that is printed already is in color,
/// the rest is a grey ghost.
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
    var dark = true

    var body: some View {
        let progress = min(max(progress, 0), 1)
        let printed = size * progress
        let inset = (size * 0.07).rounded()

        ZStack(alignment: .bottom) {
            dark ? Color.white.opacity(0.1) : Color.black.opacity(0.06)

            object(inset: inset)
                .grayscale(1)
                .opacity(0.35)

            ZStack {
                if progress < 1 {
                    color.opacity(dark ? 0.16 : 0.1)
                }
                object(inset: inset)
                    .grayscale(desaturated ? 1 : 0)
            }
            .frame(width: size, height: size)
            .mask(alignment: .bottom) {
                Rectangle().frame(height: printed)
            }

            if showsLayerLine && progress > 0 && progress < 1 {
                Rectangle()
                    .fill(color)
                    .frame(height: 2)
                    .offset(y: -printed + 1)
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

/// The print head, its tip is at the origin
struct NozzleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + w, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + w, y: rect.minY + h * 0.56))
            path.addLine(to: CGPoint(x: rect.minX + w * 0.69, y: rect.minY + h))
            path.addLine(to: CGPoint(x: rect.minX + w * 0.31, y: rect.minY + h))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.56))
            path.closeSubpath()
        }
    }
}

/// The toolpath, drawn up to the progress, optionally with the nozzle that draws it.
struct ToolpathView: View {
    let progress: Double
    let color: Color
    var trackColor: Color = .white.opacity(0.2)
    var shape = ToolpathShape(topInset: 20, bottomInset: 4, sideInset: 9, step: 9)
    var lineWidth: CGFloat = 5
    var showsNozzle = true
    var nozzleColor: Color = .white
    /// Lifted off the print, e.g. after an error
    var nozzleLifted = false

    var body: some View {
        ZStack {
            shape
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth * 0.6, lineCap: .round, lineJoin: .round))
            shape
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))

            if showsNozzle {
                GeometryReader { geometry in
                    let tip = shape.point(at: progress, in: CGRect(origin: .zero, size: geometry.size))
                    NozzleShape()
                        .fill(nozzleColor)
                        .frame(width: 16, height: 18)
                        .position(x: tip.x, y: tip.y - 9 - (nozzleLifted ? 6 : 0))
                }
            }
        }
    }
}

/// The state of a print that is not running, in a small circle at the corner of the print's picture.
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
        ToolpathView(progress: 0.45, color: .red, nozzleColor: .red, nozzleLifted: true)
            .frame(width: 343, height: 40)
    }
    .padding()
    .background(Color.black)
}
