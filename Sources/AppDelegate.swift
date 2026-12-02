import AppKit
import Combine
import SwiftUI

/// 클로저로 동작을 지정하는 메뉴 항목
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(ActionItem.fire(_:)), keyEquivalent: key)
        self.target = self
        self.state = checked ? .on : .off
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func fire(_ sender: Any?) {
        handler()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let state = AppState()
    private var controllers: [UUID: FrameWindowController] = [:]
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var bag = Set<AnyCancellable>()

    // MARK: 앱 생명주기

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupStatusItem()

        // 액자 목록이 바뀔 때마다 떠 있는 창을 맞춘다.
        state.$frames
            .sink { [weak self] frames in self?.sync(frames) }
            .store(in: &bag)

        // 처음 실행이면 빈 액자 하나와 꾸미기 창을 보여 준다.
        if state.frames.isEmpty {
            state.addFrame()
            showSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.saveNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// 이미 실행 중일 때 앱을 다시 열면 꾸미기 창을 보여 준다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: 떠 있는 창

    private func sync(_ frames: [FrameModel]) {
        let alive = Set(frames.map { $0.id })
        for id in Array(controllers.keys) where !alive.contains(id) {
            controllers[id]?.close()
            controllers[id] = nil
        }

        for (index, model) in frames.enumerated() where controllers[model.id] == nil {
            controllers[model.id] = makeController(for: model, index: index)
        }
    }

    private func makeController(for model: FrameModel, index: Int) -> FrameWindowController {
        let controller = FrameWindowController(
            model: model,
            index: index,
            state: state,
            openSettings: { [weak self] in
                self?.showSettings()
            },
            menuProvider: { [weak self, weak model] in
                guard let self = self, let model = model else { return nil }
                return self.contextMenu(for: model)
            }
        )
        controller.onNeedsRebuild = { [weak self, weak model] in
            // 지금 실행 중인 창 코드가 끝난 다음에 새 창으로 바꾼다.
            DispatchQueue.main.async {
                guard let self = self, let model = model else { return }
                guard self.state.frames.contains(where: { $0.id == model.id }) else { return }
                self.controllers[model.id]?.close()
                self.controllers[model.id] = self.makeController(for: model, index: index)
            }
        }
        return controller
    }

    // MARK: 꾸미기 창

    private func showSettings() {
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(app: state))
            let window = NSWindow(contentViewController: hosting)
            window.title = "곁에 — 액자 꾸미기"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 780, height: 640))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showSettings(selecting model: FrameModel) {
        state.selectedID = model.id
        showSettings()
    }

    // MARK: 메뉴 막대

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let symbol = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "곁에")
            if let symbol = symbol {
                symbol.isTemplate = true
                button.image = symbol
            } else {
                button.title = "♥"
            }
            button.toolTip = "곁에"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem?.menu else { return }
        menu.removeAllItems()

        menu.addItem(ActionItem("액자 꾸미기…") { [weak self] in
            self?.showSettings()
        })
        menu.addItem(ActionItem("새 액자 추가…") { [weak self] in
            self?.state.choosePhoto(for: nil)
        })
        menu.addItem(NSMenuItem.separator())

        let frames = state.frames
        for (index, model) in frames.enumerated() {
            var title = "액자 \(index + 1)"
            if model.config.hidden {
                title += " (숨김)"
            } else if model.config.locked {
                title += " (잠금)"
            }
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.addItem(ActionItem("보이기", checked: !model.config.hidden) {
                model.config.hidden.toggle()
            })
            submenu.addItem(ActionItem("잠금 (클릭 통과)", checked: model.config.locked) {
                model.config.locked.toggle()
            })
            submenu.addItem(ActionItem("화면 가운데로 가져오기") { [weak self] in
                self?.controllers[model.id]?.moveToCenter()
            })
            submenu.addItem(NSMenuItem.separator())
            submenu.addItem(ActionItem("꾸미기…") { [weak self] in
                self?.showSettings(selecting: model)
            })
            submenu.addItem(ActionItem("삭제") { [weak self] in
                self?.state.remove(model)
            })
            item.submenu = submenu
            menu.addItem(item)
        }

        if !frames.isEmpty {
            menu.addItem(NSMenuItem.separator())
            menu.addItem(ActionItem("모두 보이기") {
                for model in frames {
                    model.config.hidden = false
                }
            })
            menu.addItem(ActionItem("모두 숨기기") {
                for model in frames {
                    model.config.hidden = true
                }
            })
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(ActionItem("로그인할 때 자동으로 실행", checked: state.launchAtLogin) { [weak self] in
            guard let self = self else { return }
            self.state.setLaunchAtLogin(!self.state.launchAtLogin)
        })
        menu.addItem(NSMenuItem.separator())
        menu.addItem(ActionItem("곁에 종료", key: "q") {
            NSApp.terminate(nil)
        })
    }

    // MARK: 액자 우클릭 메뉴

    private func contextMenu(for model: FrameModel) -> NSMenu {
        let menu = NSMenu()

        menu.addItem(ActionItem("사진 바꾸기…") { [weak self] in
            self?.state.choosePhoto(for: model)
        })
        menu.addItem(ActionItem("클립보드 사진 붙여넣기") { [weak self] in
            self?.state.pasteImage(into: model)
        })
        menu.addItem(NSMenuItem.separator())

        menu.addItem(ActionItem("꾸미기…") { [weak self] in
            self?.showSettings(selecting: model)
        })

        let shapeMenu = NSMenu()
        for shape in PhotoShape.allCases {
            shapeMenu.addItem(ActionItem(shape.label, checked: model.config.shape == shape) {
                model.config.shape = shape
            })
        }
        menu.addItem(submenuItem("모양", shapeMenu))

        let frameMenu = NSMenu()
        for style in FrameStyle.allCases {
            frameMenu.addItem(ActionItem(style.label, checked: model.config.frame == style) {
                model.config.frame = style
            })
        }
        menu.addItem(submenuItem("액자", frameMenu))

        let sizeMenu = NSMenu()
        let sizes: [(String, Double)] = [("작게", 130), ("보통", 200), ("크게", 300), ("아주 크게", 420)]
        for (label, size) in sizes {
            sizeMenu.addItem(ActionItem(label, checked: abs(model.config.size - size) < 0.5) {
                model.config.size = size
            })
        }
        menu.addItem(submenuItem("크기", sizeMenu))

        menu.addItem(NSMenuItem.separator())
        menu.addItem(ActionItem("항상 위에 표시", checked: model.config.alwaysOnTop) {
            model.config.alwaysOnTop.toggle()
        })
        menu.addItem(ActionItem("잠금 (클릭 통과)", checked: model.config.locked) {
            model.config.locked.toggle()
        })
        menu.addItem(ActionItem("숨기기") {
            model.config.hidden = true
        })

        menu.addItem(NSMenuItem.separator())
        menu.addItem(ActionItem("새 액자 추가…") { [weak self] in
            self?.state.choosePhoto(for: nil)
        })
        menu.addItem(ActionItem("이 액자 삭제") { [weak self] in
            self?.state.remove(model)
        })

        menu.addItem(NSMenuItem.separator())
        menu.addItem(ActionItem("곁에 종료") {
            NSApp.terminate(nil)
        })
        return menu
    }

    private func submenuItem(_ title: String, _ submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    // MARK: 기본 메뉴 (⌘C/⌘V/⌘W/⌘Q 단축키가 동작하도록)

    private func setupMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "곁에 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "편집")
        editMenu.addItem(NSMenuItem(title: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(NSMenuItem(title: "잘라내기", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "윈도우")
        windowMenu.addItem(NSMenuItem(title: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }
}

@main
enum GyeoteMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
