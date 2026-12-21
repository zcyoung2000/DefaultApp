import AppKit

/// 选择器只在后台读取、解码小尺寸图标，滚动时复用内存中的结果。
actor AppIconCache {
    static let shared = AppIconCache()
    private static let loaderQueue = DispatchQueue(label: "DefaultApp.picker-icons", qos: .userInitiated)
    private static let pixelSize = 128

    private let cache = NSCache<NSString, CGImage>()
    private var inFlight: [String: Task<CGImage?, Never>] = [:]

    init() {
        cache.countLimit = 512
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func image(for path: String) async -> CGImage? {
        if let image = cache.object(forKey: path as NSString) { return image }
        if let task = inFlight[path] { return await task.value }

        let task = Task<CGImage?, Never> {
            await withCheckedContinuation { continuation in
                Self.loaderQueue.async {
                    let image = autoreleasepool { Self.loadImage(at: path) }
                    continuation.resume(returning: image)
                }
            }
        }
        inFlight[path] = task
        let image = await task.value
        inFlight[path] = nil
        if let image {
            cache.setObject(image, forKey: path as NSString, cost: image.bytesPerRow * image.height)
        }
        return image
    }

    private static func loadImage(at path: String) -> CGImage? {
        let icon = NSWorkspace.shared.icon(forFile: path)
        var proposedRect = CGRect(x: 0, y: 0, width: pixelSize / 2, height: pixelSize / 2)
        let transform = NSAffineTransform()
        transform.scale(by: 2)
        let hints: [NSImageRep.HintKey: Any] = [.ctm: transform]
        guard let source = icon.cgImage(forProposedRect: &proposedRect, context: nil, hints: hints),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: pixelSize, height: pixelSize,
                bitsPerComponent: 8, bytesPerRow: pixelSize * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        return context.makeImage()
    }
}
