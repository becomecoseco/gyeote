import AppKit
import Combine
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// 액자 하나 (설정 + 불러온 사진)
final class FrameModel: ObservableObject, Identifiable {
    let id: UUID
    @Published var config: FrameConfig
    @Published private(set) var image: NSImage? = nil
    @Published private(set) var thumbnail: NSImage? = nil

    init(config: FrameConfig) {
        self.id = config.id
        self.config = config
        reloadImage()
    }

    func reloadImage() {
        if let name = config.imageFile, let loaded = Storage.loadImage(named: name) {
            image = loaded
            thumbnail = Storage.loadThumbnail(named: name) ?? loaded
        } else {
            image = nil
            thumbnail = nil
        }
    }
}

/// 앱 전체 상태: 액자 목록, 선택된 액자, 저장
final class AppState: ObservableObject {
    @Published private(set) var frames: [FrameModel] = []
    @Published var selectedID: UUID? = nil
    @Published private(set) var launchAtLogin: Bool = false

    private var configWatchers: [UUID: AnyCancellable] = [:]
    private let saveRequests = PassthroughSubject<Void, Never>()
    private var bag = Set<AnyCancellable>()

    init() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)

        saveRequests
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.saveNow() }
            .store(in: &bag)

        for config in Storage.loadConfigs() {
            attach(FrameModel(config: config))
        }
        selectedID = frames.first?.id
    }

    var selected: FrameModel? {
        if let id = selectedID, let match = frames.first(where: { $0.id == id }) {
            return match
        }
        return frames.first
    }

    func index(of model: FrameModel) -> Int {
        frames.firstIndex(where: { $0.id == model.id }) ?? 0
    }

    // MARK: 액자 추가·삭제

    private func attach(_ model: FrameModel) {
        frames.append(model)
        configWatchers[model.id] = model.$config
            .dropFirst()
            .sink { [weak self] _ in self?.saveRequests.send(()) }
    }

    @discardableResult
    func addFrame(imageFile: String? = nil) -> FrameModel {
        var config = FrameConfig()
        config.imageFile = imageFile
        let model = FrameModel(config: config)
        attach(model)
        selectedID = model.id
        saveRequests.send(())
        return model
    }

    func remove(_ model: FrameModel) {
        configWatchers[model.id] = nil
        frames.removeAll { $0.id == model.id }
        if let name = model.config.imageFile {
            Storage.deleteImage(named: name)
        }
        if selectedID == model.id {
            selectedID = frames.first?.id
        }
        saveRequests.send(())
    }

    func saveNow() {
        Storage.save(frames.map { $0.config })
    }

    // MARK: 사진 넣기

    /// 사진 파일을 액자에 넣는다. `model`이 nil이면 새 액자를 만든다.
    @discardableResult
    func importPhoto(from url: URL, into model: FrameModel?) -> Bool {
        guard let name = Storage.importImage(from: url) else {
            showError("이 파일은 사진으로 열 수 없어요.")
            return false
        }
        place(imageFile: name, into: model)
        return true
    }

    @discardableResult
    func importPhoto(_ image: NSImage, into model: FrameModel?) -> Bool {
        guard let name = Storage.importImage(image) else {
            showError("이 사진을 저장하지 못했어요.")
            return false
        }
        place(imageFile: name, into: model)
        return true
    }

    private func place(imageFile name: String, into model: FrameModel?) {
        guard let model = model else {
            addFrame(imageFile: name)
            return
        }
        let old = model.config.imageFile
        var config = model.config
        config.imageFile = name
        config.zoom = 1
        config.offsetX = 0
        config.offsetY = 0
        model.config = config
        model.reloadImage()
        if let old = old, old != name {
            Storage.deleteImage(named: old)
        }
    }

    /// 파일 선택 창을 띄워 사진을 고른다. `model`이 nil이면 새 액자를 만든다.
    func choosePhoto(for model: FrameModel?) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "사진 고르기"
        panel.prompt = "선택"
        panel.allowedContentTypes = [UTType.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            importPhoto(from: url, into: model)
        }
    }

    func pasteImage(into model: FrameModel?) {
        let pasteboard = NSPasteboard.general
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
           let url = urls.first {
            importPhoto(from: url, into: model)
            return
        }
        if let image = NSImage(pasteboard: pasteboard) {
            importPhoto(image, into: model)
            return
        }
        showError("클립보드에 사진이 없어요. 사진을 복사한 뒤 다시 시도해 주세요.")
    }

    // MARK: 로그인 시 자동 실행

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            showError("자동 실행 설정을 바꾸지 못했어요.\n시스템 설정 > 일반 > 로그인 항목에서 직접 추가할 수 있어요.\n\n(\(error.localizedDescription))")
        }
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    // MARK: 알림

    private func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "곁에"
        alert.informativeText = message
        alert.addButton(withTitle: "확인")
        alert.runModal()
    }
}
