import AppKit

enum WorkflowStatusIcon {
    /// The Halo ring with a dot inside: agents are working.
    @MainActor
    static func activeImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 3.5, dy: 3.5))
            ring.lineWidth = 2
            NSColor.black.setStroke()
            ring.stroke()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 7, dy: 7)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
