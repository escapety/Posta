import SwiftUI

/// 单条剪切板记录行视图
struct ClipboardItemRow: View {
    let item: ClipboardItem
    let displayNumber: Int   // 1-9 display number
    let isSelected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void
    let onToggleFavorite: () -> Void

    @State private var isHovered = false

    private var isImage: Bool { item.contentType == .image }
    private var rowHeight: CGFloat { isImage ? 44 : 28 }
    private let thumbnailSize: CGFloat = 36

    var body: some View {
        HStack(spacing: 6) {
            // Number badge
            Text("\(displayNumber)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(isSelected ? .accentColor : .secondary)
                .frame(width: 14, height: 14)
                .background(
                    isSelected
                        ? Color.accentColor.opacity(0.2)
                        : Color.secondary.opacity(0.1)
                )
                .cornerRadius(3)

            // Thumbnail for images, icon for others
            if isImage {
                ImageThumbnail(path: item.content, size: thumbnailSize)
            } else {
                contentTypeIcon
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(width: 14)
            }

            // Content preview
            contentPreview
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundColor(.primary)

            Spacer(minLength: 4)

            // Time
            Text(item.timeAgo)
                .font(.system(size: 9))
                .foregroundColor(.secondary.opacity(0.7))
                .lineLimit(1)
                .layoutPriority(-1)

            // Action buttons on hover/select
            if isHovered || isSelected {
                HStack(spacing: 2) {
                    Button(action: onToggleFavorite) {
                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundColor(item.isFavorite ? .yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(item.isFavorite ? "Unfavorite" : "Favorite")

                    Button(action: onDelete) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Delete")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isImage ? 3 : 4)
        .frame(height: rowHeight)
        .background(
            isSelected
                ? Color.accentColor.opacity(0.18)
                : (isHovered ? Color.accentColor.opacity(0.07) : Color.clear)
        )
        .cornerRadius(5)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(displayNumber). \(item.preview)")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var contentTypeIcon: some View {
        switch item.contentType {
        case .text:     Image(systemName: "doc.text")
        case .richText: Image(systemName: "doc.richtext")
        case .url:      Image(systemName: "link")
        case .image:    Image(systemName: "photo")
        case .filePath: Image(systemName: "folder")
        }
    }

    @ViewBuilder
    private var contentPreview: some View {
        if isImage {
            Text(item.preview)
                .foregroundColor(.secondary)
        } else {
            Text(item.preview)
        }
    }
}

// MARK: - Image Thumbnail

struct ImageThumbnail: View {
    let path: String
    let size: CGFloat

    @State private var nsImage: NSImage?
    @State private var showPreview = false
    @State private var hoverTask: DispatchWorkItem?

    /// 预览图最大尺寸
    private let previewMaxSize: CGFloat = 200

    var body: some View {
        Group {
            if let nsImage = nsImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                    .cornerRadius(4)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .frame(width: size, height: size)
            }
        }
        .onHover { hovering in
            hoverTask?.cancel()
            if hovering {
                let task = DispatchWorkItem { showPreview = true }
                hoverTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: task)
            } else {
                let task = DispatchWorkItem { showPreview = false }
                hoverTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: task)
            }
        }
        .popover(isPresented: $showPreview, arrowEdge: .trailing) {
            ImagePreview(path: path, maxSize: previewMaxSize)
        }
        .onAppear {
            loadThumbnail()
        }
        .onDisappear {
            hoverTask?.cancel()
            hoverTask = nil
            showPreview = false
        }
    }

    private func loadThumbnail() {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let image = NSImage(contentsOfFile: path),
                  let tiffData = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiffData)
            else { return }

            let targetPixels = size * 2  // @2x retina
            let origW = CGFloat(bitmap.pixelsWide)
            let origH = CGFloat(bitmap.pixelsHigh)
            guard origW > 0, origH > 0 else { return }
            let scale = min(targetPixels / origW, targetPixels / origH, 1.0)
            let newW = max(1, Int(origW * scale))
            let newH = max(1, Int(origH * scale))

            guard let resized = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: newW,
                pixelsHigh: newH,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else { return }

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: resized)
            image.draw(in: NSRect(x: 0, y: 0, width: newW, height: newH),
                       from: .zero,
                       operation: .copy,
                       fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()

            let thumbnail = NSImage(size: NSSize(width: newW, height: newH))
            thumbnail.addRepresentation(resized)

            DispatchQueue.main.async {
                nsImage = thumbnail
            }
        }
    }
}

// MARK: - Image Preview (popover on hover)

struct ImagePreview: View {
    let path: String
    let maxSize: CGFloat

    @State private var nsImage: NSImage?

    var body: some View {
        Group {
            if let nsImage = nsImage {
                let imgSize = nsImage.size
                if imgSize.width > 0, imgSize.height > 0 {
                    let scale = min(maxSize / imgSize.width, maxSize / imgSize.height, 1.0)
                    let w = imgSize.width * scale
                    let h = imgSize.height * scale

                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: w, height: h)
                } else {
                    Image(nsImage: nsImage)
                        .frame(width: 80, height: 80)
                }
            } else {
                ProgressView()
                    .frame(width: 80, height: 80)
            }
        }
        .padding(6)
        .onAppear {
            loadImage()
        }
    }

    private func loadImage() {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let image = NSImage(contentsOfFile: path) else { return }
            DispatchQueue.main.async {
                nsImage = image
            }
        }
    }
}
