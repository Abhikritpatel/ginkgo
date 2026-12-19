import SwiftUI
import ServiceManagement

struct ControlCentre: View {
    @ObservedObject var store: Store
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ginkgo").font(.title2.weight(.semibold))
                    Text(store.s.isOn ? "Growing on your desktop" : "Resting").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Show tree", isOn: $store.s.isOn).toggleStyle(.switch).controlSize(.large).labelsHidden()
                    .help("Show or hide the tree (Control-Option-Command-T)")
            }
            Group {
                palettes
                if store.s.palette == .custom { leafColour }
                Divider()
                section("Tree") {
                    slider("Size", $store.s.size, 0.4...1.3)
                    slider("Position", $store.s.positionX, -0.9...0.9)
                    slider("Fullness", $store.s.fullness, 0.2...1.5)
                    slider("Character size", $store.s.cell, 7...20)
                    row("Characters") {
                        Picker("Characters", selection: $store.s.charSet) { ForEach(CharSet.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden()
                    }
                    if store.s.charSet == .custom {
                        row("Your text") { TextField("Letters to use", text: $store.s.customChars).textFieldStyle(.roundedBorder) }
                    }
                }
                Divider()
                section("Motion") {
                    slider("Wind", $store.s.wind, 0...3)
                    slider("Falling leaves", $store.s.leafFall, 0...4)
                    slider("Shimmer", $store.s.shimmer, 0...3)
                }
                Divider()
                section("Light") {
                    slider("Glow", $store.s.glow, 0...2.5)
                    slider("Brightness", $store.s.brightness, 0.3...1.4)
                    slider("Stars", $store.s.stars, 0...3)
                    slider("Night sky", $store.s.backdrop, 0...1)
                        .help("Turn down to let your wallpaper show through")
                }
                Divider()
                section("System") {
                    row("Frame rate") {
                        Picker("Frame rate", selection: $store.s.fps) { Text("30 fps").tag(30); Text("60 fps").tag(60) }.pickerStyle(.segmented).labelsHidden()
                    }
                    Toggle("Show on all displays", isOn: $store.s.allDisplays)
                    Toggle("Hide desktop icons", isOn: $store.s.hideIcons)
                        .help("Hides every file and folder on the desktop while the tree is showing, and brings them back, in place, when it's off")
                }
            }
            .disabled(!store.s.isOn).opacity(store.s.isOn ? 1 : 0.45)
            Toggle("Open at login", isOn: Binding(get: { atLogin }, set: { on in
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = false }
                catch { loginError = true }
                atLogin = SMAppService.mainApp.status == .enabled
            }))
            if loginError { Text("macOS did not allow this. Add Ginkgo in System Settings, under Login Items.").font(.caption).foregroundStyle(.secondary) }
            HStack {
                Button("New tree") { store.s.seed = UInt32.random(in: 2...99999) }.disabled(!store.s.isOn)
                Button("Reset") { var d = TreeSettings(); d.isOn = store.s.isOn; store.s = d }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .controlSize(.small)
        .padding(18).frame(width: 350)
    }

    private var palettes: some View {
        HStack(spacing: 0) {
            ForEach(Palette.allCases) { p in
                let ramp = p.ramp(custom: store.s.customColor), on = store.s.palette == p
                Button { store.s.palette = p } label: {
                    VStack(spacing: 5) {
                        Circle().fill(LinearGradient(colors: [ramp[3].color, ramp[2].color, ramp[1].color], startPoint: .top, endPoint: .bottom))
                            .frame(width: 28, height: 28)
                            .padding(3).overlay(Circle().strokeBorder(Color.primary.opacity(on ? 0.9 : 0), lineWidth: 2))
                        Text(p.rawValue).font(.system(size: 10)).foregroundStyle(on ? .primary : .secondary).fixedSize()
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var leafColour: some View {
        HStack {
            Text("Leaf colour")
            Spacer()
            ColorPicker("Leaf colour", selection: Binding(get: { store.s.customColor.color }, set: { c in
                if let n = NSColor(c).usingColorSpace(.sRGB) { store.s.customColor = RGB(Float(n.redComponent), Float(n.greenComponent), Float(n.blueComponent)) }
            }), supportsOpacity: false).labelsHidden()
        }
    }

    private func section<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(t).font(.headline); c() }
    }
    private func row<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack { Text(t).frame(width: 96, alignment: .leading); c().frame(maxWidth: .infinity) }
    }
    private func slider(_ t: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        row(t) { Slider(value: v, in: r) { Text(t) }.labelsHidden() }
    }
}
