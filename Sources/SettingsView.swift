import AppKit
import SwiftUI

/// 액자 꾸미기 창
struct SettingsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if let model = app.selected {
                    PreviewPane(model: model)
                        .id(model.id)
                } else {
                    Color(nsColor: NSColor.windowBackgroundColor)
                }
                Divider()
                FrameStrip(app: app)
            }
            .frame(width: 300)

            Divider()

            if let model = app.selected {
                ControlsView(app: app, model: model)
                    .id(model.id)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 34))
                        .foregroundColor(.pink)
                    Text("왼쪽 아래 + 버튼으로 액자를 추가해 주세요")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 720, minHeight: 560)
    }
}

// MARK: - 미리보기

struct PreviewPane: View {
    @ObservedObject var model: FrameModel
    @State private var dragBase: CGPoint? = nil

    var body: some View {
        GeometryReader { geo in
            let box = CGSize(width: max(40, geo.size.width - 36), height: max(40, geo.size.height - 64))
            let preview = model.config.fitted(in: box)
            ZStack {
                LinearGradient(colors: [Color(red: 0.33, green: 0.42, blue: 0.60),
                                        Color(red: 0.69, green: 0.57, blue: 0.72)],
                               startPoint: .top,
                               endPoint: .bottom)
                PhotoFrameView(config: preview, image: model.image)
                    .gesture(panGesture(preview))
                VStack {
                    Spacer()
                    Text(model.image == nil ? "사진을 넣으면 여기에서 미리 볼 수 있어요" : "사진을 드래그해서 위치를 맞춰 보세요")
                        .font(.system(size: 11))
                        .foregroundColor(Color.white.opacity(0.85))
                        .padding(.bottom, 10)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    /// 미리보기에서 사진을 끌어 모양 안에서의 위치를 맞춘다.
    private func panGesture(_ preview: FrameConfig) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                guard let image = model.image else { return }
                let base = dragBase ?? CGPoint(x: model.config.offsetX, y: model.config.offsetY)
                if dragBase == nil {
                    dragBase = base
                }
                let layout = FrameLayout(preview)
                let draw = FrameLayout.imageDraw(imageSize: image.size,
                                                 photo: layout.photo,
                                                 zoom: CGFloat(preview.zoom))
                var config = model.config
                if draw.overflow.width > 0.5 {
                    let next = Double(base.x) + Double(value.translation.width / draw.overflow.width)
                    config.offsetX = min(1, max(-1, next))
                }
                if draw.overflow.height > 0.5 {
                    let next = Double(base.y) + Double(value.translation.height / draw.overflow.height)
                    config.offsetY = min(1, max(-1, next))
                }
                model.config = config
            }
            .onEnded { _ in
                dragBase = nil
            }
    }
}

// MARK: - 액자 목록

struct FrameStrip: View {
    @ObservedObject var app: AppState

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(app.frames) { model in
                        FrameThumb(model: model, selected: app.selected?.id == model.id)
                            .onTapGesture {
                                app.selectedID = model.id
                            }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }

            Button {
                app.choosePhoto(for: nil)
            } label: {
                Image(systemName: "plus")
            }
            .help("새 액자 추가")

            Button {
                if let model = app.selected {
                    app.remove(model)
                }
            } label: {
                Image(systemName: "trash")
            }
            .help("선택한 액자 삭제")
            .disabled(app.selected == nil)
        }
        .padding(.trailing, 10)
        .frame(height: 64)
    }
}

struct FrameThumb: View {
    @ObservedObject var model: FrameModel
    let selected: Bool

    var body: some View {
        ZStack {
            if let thumbnail = model.thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Color.pink.opacity(0.45)
                Image(systemName: "heart.fill")
                    .foregroundColor(.white)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selected ? Color.accentColor : Color.primary.opacity(0.15),
                        lineWidth: selected ? 2.5 : 1)
        )
        .opacity(model.config.hidden ? 0.45 : 1)
        .contentShape(Rectangle())
    }
}

// MARK: - 조절 항목

struct ControlsView: View {
    @ObservedObject var app: AppState
    @ObservedObject var model: FrameModel

    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]

    var body: some View {
        Form {
            Section("사진") {
                HStack {
                    Button("사진 고르기…") {
                        app.choosePhoto(for: model)
                    }
                    Button("클립보드에서 붙여넣기") {
                        app.pasteImage(into: model)
                    }
                    Spacer()
                }
                Slider(value: $model.config.zoom, in: 1...4) {
                    Text("확대")
                }
                Picker("색감", selection: $model.config.filter) {
                    ForEach(PhotoFilter.allCases) { filter in
                        Text(filter.label).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("모양") {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(PhotoShape.allCases) { shape in
                        OptionTile(title: shape.label,
                                   selected: model.config.shape == shape,
                                   action: { model.config.shape = shape }) {
                            FrameShape(kind: shape, cornerFraction: 0.24)
                                .fill(Color.accentColor.opacity(0.8))
                                .frame(width: shape.usesAspect && shape != .rounded ? 30 : 38, height: 38)
                        }
                    }
                }
                if model.config.shape.usesAspect {
                    Picker("비율", selection: $model.config.aspect) {
                        ForEach(AspectChoice.allCases) { aspect in
                            Text(aspect.label).tag(aspect)
                        }
                    }
                }
                if model.config.shape == .rounded {
                    Slider(value: $model.config.cornerRadius, in: 0.02...0.5) {
                        Text("모서리 둥글기")
                    }
                }
            }

            Section("액자") {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(FrameStyle.allCases) { style in
                        OptionTile(title: style.label,
                                   selected: model.config.frame == style,
                                   action: { model.config.frame = style }) {
                            PhotoFrameView(config: sample(style), image: model.thumbnail, showsHint: false)
                        }
                    }
                }
                if model.config.frame.usesColor {
                    colorRow
                }
                if model.config.frame.usesWidth {
                    Slider(value: $model.config.frameWidth, in: 0.01...0.2) {
                        Text("두께")
                    }
                }
                if model.config.frame == .polaroid {
                    TextField("문구", text: $model.config.caption, prompt: Text("예: 우리 첫 여행"))
                }
            }

            Section("화면에 띄우기") {
                Slider(value: $model.config.size, in: FrameWindowController.sizeRange) {
                    Text("크기")
                }
                Slider(value: $model.config.rotation, in: -20...20) {
                    Text("기울기")
                }
                Slider(value: $model.config.opacity, in: 0.2...1) {
                    Text("투명도")
                }
                Toggle("그림자", isOn: $model.config.shadow)
                Toggle("항상 다른 창 위에 표시", isOn: $model.config.alwaysOnTop)
                Toggle("잠금 (클릭이 사진을 통과)", isOn: $model.config.locked)
                Toggle("숨기기", isOn: $model.config.hidden)
            }

            Section("일반") {
                Toggle("로그인할 때 자동으로 실행", isOn: Binding(
                    get: { app.launchAtLogin },
                    set: { app.setLaunchAtLogin($0) }
                ))
            }
        }
        .formStyle(.grouped)
    }

    /// 액자 종류 견본 (현재 모양·사진 그대로, 액자만 바꿔서 작게)
    private func sample(_ style: FrameStyle) -> FrameConfig {
        var config = model.config
        config.frame = style
        config.rotation = 0
        config.shadow = false
        config.opacity = 1
        config.caption = ""
        config.frameWidth = max(config.frameWidth, 0.07)
        return config.fitted(in: CGSize(width: 56, height: 46))
    }

    private var colorRow: some View {
        HStack(spacing: 7) {
            Text("색")
            Spacer()
            ForEach(0..<RGBA.palette.count, id: \.self) { index in
                let swatch = RGBA.palette[index]
                let isCurrent = (model.config.frameColor == swatch)
                Button {
                    model.config.frameColor = swatch
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle().stroke(isCurrent ? Color.accentColor : Color.primary.opacity(0.25),
                                            lineWidth: isCurrent ? 2.5 : 1)
                        )
                }
                .buttonStyle(.plain)
            }
            ColorPicker("액자 색", selection: Binding(
                get: { model.config.frameColor.color },
                set: { model.config.frameColor = RGBA($0) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
    }
}

/// 모양·액자 선택용 타일
struct OptionTile<Content: View>: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    let content: Content

    init(title: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.selected = selected
        self.action = action
        self.content = content()
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                content
                    .frame(width: 58, height: 48)
                Text(title)
                    .font(.system(size: 10))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
