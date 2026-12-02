import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// 테두리 없는 투명한 떠 있는 창. 클릭해도 작업 중인 앱의 포커스를 빼앗지 않는다.
final class FramePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// 떠 있는 창 안에 들어가는 SwiftUI 내용
struct FrameHostView: View {
    @ObservedObject var model: FrameModel

    var body: some View {
        PhotoFrameView(config: model.config, image: model.image)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 마우스·드래그 앤 드롭을 처리하는 뷰. SwiftUI 내용 위의 모든 입력을 대신 받는다.
final class InteractionView: NSView {
    var onDoubleClick: (() -> Void)?
    var onMagnify: ((CGFloat) -> Void)?
    var onDropFile: ((URL) -> Void)?
    var onDropImage: ((NSImage) -> Void)?
    var menuProvider: (() -> NSMenu?)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        var types: [NSPasteboard.PasteboardType] = [.fileURL, .tiff, .png]
        for type in NSFilePromiseReceiver.readableDraggedTypes {
            types.append(NSPasteboard.PasteboardType(type))
        }
        registerForDraggedTypes(types)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // 안쪽 SwiftUI 뷰가 아니라 이 뷰가 입력을 받는다.
    override func hitTest(_ point: NSPoint) -> NSView? {
        return super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    override var mouseDownCanMoveWindow: Bool {
        return false
    }

    // MARK: 마우스

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            if let menu = menuProvider?() {
                NSMenu.popUpContextMenu(menu, with: event, for: self)
            }
            return
        }
        if event.clickCount >= 2 {
            onDoubleClick?()
        } else {
            window?.performDrag(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        return menuProvider?()
    }

    override func magnify(with event: NSEvent) {
        onMagnify?(event.magnification)
    }

    override func scrollWheel(with event: NSEvent) {
        // ⌥(option) + 스크롤로 크기 조절
        if event.modifierFlags.contains(.option) {
            onMagnify?(event.scrollingDeltaY * 0.004)
        } else {
            super.scrollWheel(with: event)
        }
    }

    // MARK: 드래그 앤 드롭

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard

        // 1) Finder 등에서 끌어온 사진 파일
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
           let url = urls.first {
            onDropFile?(url)
            return true
        }

        // 2) 사진 앱처럼 파일을 "약속"만 해 주는 경우
        if let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver],
           let receiver = receivers.first {
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("gyeote-drop-" + UUID().uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            receiver.receivePromisedFiles(atDestination: destination, options: [:], operationQueue: OperationQueue.main) { [weak self] url, error in
                if error == nil {
                    self?.onDropFile?(url)
                }
            }
            return true
        }

        // 3) 브라우저 등에서 끌어온 이미지 데이터
        if let image = NSImage(pasteboard: pasteboard) {
            onDropImage?(image)
            return true
        }
        return false
    }
}

/// 액자 하나의 떠 있는 창을 관리한다.
final class FrameWindowController: NSObject {
    let model: FrameModel
    private let panel: FramePanel
    private let interaction: InteractionView
    private var bag = Set<AnyCancellable>()

    /// 창을 새로 만들어야 할 때 (잠금 해제 직후) 호출된다.
    var onNeedsRebuild: (() -> Void)?

    static let sizeRange: ClosedRange<Double> = 60...700

    init(model: FrameModel,
         index: Int,
         state: AppState,
         openSettings: @escaping () -> Void,
         menuProvider: @escaping () -> NSMenu?) {
        self.model = model

        let size = FrameLayout(model.config).window
        let rect = NSRect(x: 0, y: 0, width: size.width, height: size.height)
        panel = FramePanel(contentRect: rect,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered,
                           defer: false)
        interaction = InteractionView(frame: rect)
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = NSColor.clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let hosting = NSHostingView(rootView: FrameHostView(model: model))
        hosting.sizingOptions = []
        hosting.frame = interaction.bounds
        hosting.autoresizingMask = [.width, .height]
        interaction.addSubview(hosting)
        panel.contentView = interaction

        interaction.menuProvider = menuProvider
        interaction.onDoubleClick = { [weak state, weak model] in
            if let model = model {
                state?.selectedID = model.id
            }
            openSettings()
        }
        interaction.onMagnify = { [weak model] delta in
            guard let model = model else { return }
            let range = FrameWindowController.sizeRange
            let next = model.config.size * (1 + Double(delta))
            model.config.size = min(range.upperBound, max(range.lowerBound, next))
        }
        interaction.onDropFile = { [weak state, weak model] url in
            guard let model = model else { return }
            state?.importPhoto(from: url, into: model)
        }
        interaction.onDropImage = { [weak state, weak model] image in
            guard let model = model else { return }
            state?.importPhoto(image, into: model)
        }

        placeInitially(index: index)
        apply(model.config)

        // 설정이 바뀌면 창 크기·레벨·잠금 상태를 맞춘다.
        model.$config
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] config in self?.apply(config) }
            .store(in: &bag)

        // 창을 옮기면 위치를 기억한다.
        NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: panel)
            .debounce(for: .milliseconds(350), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.rememberPosition() }
            .store(in: &bag)
    }

    func close() {
        bag.removeAll()
        panel.orderOut(nil)
        panel.close()
    }

    /// 창을 현재 화면 가운데로 가져온다 (화면 밖으로 나갔을 때).
    func moveToCenter() {
        let visible = FrameWindowController.mainVisibleFrame()
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
        if !model.config.hidden {
            panel.orderFrontRegardless()
        }
        rememberPosition()
    }

    // MARK: 내부

    private func apply(_ config: FrameConfig) {
        let size = FrameLayout(config).window
        let old = panel.frame
        if abs(old.width - size.width) > 0.5 || abs(old.height - size.height) > 0.5 {
            // 가운데를 고정한 채 크기만 바꾼다.
            let frame = NSRect(x: old.midX - size.width / 2,
                               y: old.midY - size.height / 2,
                               width: size.width,
                               height: size.height)
            panel.setFrame(frame, display: true)
        }

        panel.level = config.alwaysOnTop ? NSWindow.Level.floating : NSWindow.Level.normal

        // 잠금 = 창 전체가 클릭을 통과시킨다.
        // 평소에는 이 값을 건드리지 않는다: 손대지 않은 투명 창은 macOS가 알아서
        // 투명한 부분(그림자 여백, 하트 바깥 등)의 클릭을 아래 창으로 넘겨 주는데,
        // 값을 한 번이라도 직접 지정하면 그 자동 동작이 꺼지기 때문이다.
        if config.locked {
            if !panel.ignoresMouseEvents {
                panel.ignoresMouseEvents = true
            }
        } else if panel.ignoresMouseEvents {
            // 잠금 해제: 자동 동작을 되살리려면 창을 새로 만들어야 한다.
            rememberPosition()
            onNeedsRebuild?()
            return
        }

        if config.hidden {
            if panel.isVisible {
                panel.orderOut(nil)
            }
        } else if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    private func placeInitially(index: Int) {
        let size = panel.frame.size

        if let cx = model.config.centerX, let cy = model.config.centerY {
            let center = NSPoint(x: cx, y: cy)
            let onScreen = NSScreen.screens.contains { $0.frame.insetBy(dx: 16, dy: 16).contains(center) }
            if onScreen {
                panel.setFrameOrigin(NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
                return
            }
        }

        // 처음에는 화면 오른쪽 위에 둔다. 여러 개면 조금씩 어긋나게.
        let visible = FrameWindowController.mainVisibleFrame()
        let step = CGFloat(index % 6) * 36
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 28 - step,
                                     y: visible.maxY - size.height - 28 - step))
    }

    private func rememberPosition() {
        let frame = panel.frame
        let cx = Double(frame.midX)
        let cy = Double(frame.midY)
        if let oldX = model.config.centerX, let oldY = model.config.centerY,
           abs(oldX - cx) < 1, abs(oldY - cy) < 1 {
            return
        }
        var config = model.config
        config.centerX = cx
        config.centerY = cy
        model.config = config
    }

    private static func mainVisibleFrame() -> NSRect {
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            return screen.visibleFrame
        }
        return NSRect(x: 0, y: 0, width: 1280, height: 800)
    }
}
