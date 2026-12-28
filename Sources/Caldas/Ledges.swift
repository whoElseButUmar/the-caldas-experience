#if WINDOWS_PORT
import Foundation
#else
import AppKit
#endif

// Window Server supplies front-to-back rectangles in top-left desktop coordinates.
// Retain only the exposed parts of ordinary window tops, never titles or pixels.
enum Ledges {
    struct Window {
        let id: UInt32
        let rect: CGRect
    }

    #if !WINDOWS_PORT
    static func visible(in frame: CGRect, scale: CGFloat, desktopTop: CGFloat) -> [Perch] {
        exposed(windows(in: frame, desktopTop: desktopTop), in: frame, scale: scale)
    }

    static func windows(in frame: CGRect, desktopTop: CGFloat) -> [Window] {
        guard
            let rows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var windows = [Window]()
        for row in rows {
            guard row[kCGWindowLayer as String] as? Int == 0,
                row[kCGWindowOwnerPID as String] as? Int32 != ownPID,
                let id = row[kCGWindowNumber as String] as? UInt32, id != 0,
                (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                var r = CGRect(dictionaryRepresentation: bounds),
                !r.isEmpty, !r.isInfinite
            else { continue }
            r.origin.y = desktopTop - r.maxY
            if r.intersects(frame) { windows.append(Window(id: id, rect: r)) }
            if windows.count == 64 { break }
        }
        return windows
    }

    #endif

    static func exposed(_ windows: [Window], in frame: CGRect, scale s: CGFloat) -> [Perch] {
        let floor = Perch.floor(frame, s)
        var available = [Perch]()
        for (i, window) in windows.enumerated() {
            let r = window.rect
            let y = r.maxY + Perch.pawOffset * s
            guard r.height >= 60, r.width >= 120 * s, y > floor.y + 44 * s,
                y <= frame.maxY - 146 * s
            else { continue }
            var pieces = [r.intersection(frame)]
            for front in windows.prefix(i) {
                let cover = front.rect
                guard cover.minY < r.maxY + 4, cover.maxY >= r.maxY - 3 else { continue }
                pieces = pieces.flatMap { part -> [CGRect] in
                    if cover.maxX <= part.minX || cover.minX >= part.maxX { return [part] }
                    var result = [CGRect]()
                    if cover.minX > part.minX {
                        result.append(
                            CGRect(x: part.minX, y: part.minY, width: cover.minX - part.minX, height: part.height))
                    }
                    if cover.maxX < part.maxX {
                        result.append(
                            CGRect(x: cover.maxX, y: part.minY, width: part.maxX - cover.maxX, height: part.height))
                    }
                    return result
                }
                if pieces.isEmpty { break }
            }
            for piece in pieces {
                let left = max(floor.left, piece.minX + 51 * s)
                let right = min(floor.right, piece.maxX - 51 * s)
                if right - left >= 16 * s {
                    available.append(Perch(id: window.id, left: left, right: right, y: y))
                }
            }
        }
        return available
    }
}
