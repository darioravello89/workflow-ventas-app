import SwiftUI
import AppKit

enum XSoftBrand {
    static var mark: NSImage {
        if let url = Bundle.main.url(forResource: "xsoft-mark", withExtension: "png"), let image = NSImage(contentsOf: url) { return image }
        return NSImage(named: NSImage.applicationIconName) ?? NSImage(size: NSSize(width: 24, height: 24))
    }
    static var menuMark: NSImage {
        let image = mark.copy() as! NSImage
        image.size = NSSize(width: 20, height: 20)
        image.isTemplate = false
        return image
    }
}
