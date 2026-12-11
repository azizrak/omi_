import AppKit
import SwiftUI

private enum SheetView: String, CaseIterable { case transcript = "Transcript", summary = "Summary" }

private final class Lifecycle: NSObject, NSApplicationDelegate {
    weak var session: Session?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let session, session.phase != .idle else { return .terminateNow }
        session.whenFinished = { sender.reply(toApplicationShouldTerminate: true) }
        session.stop()
        return .terminateLater
    }
}

@main
struct TalorApp: App {
    @NSApplicationDelegateAdaptor(Lifecycle.self) private var lifecycle
    @StateObject private var session = Session()
    var body: some Scene {
        Window("Talor", id: "studio") {
            Studio(session: session)
                .frame(minWidth: 520, minHeight: 440)
                .onAppear { lifecycle.session = session }
                .onDisappear { session.stop() }
        }
        .defaultSize(width: 740, height: 560)
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private struct Studio: View {
    @ObservedObject var session: Session
    @State private var tab = SheetView.transcript
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var theme
    @Namespace private var underline
    private var ink: Color { theme == .dark ? Color(white: 0.93) : Color(white: 0.12) }
    private var paper: Color { theme == .dark ? Color(white: 0.095) : Color(red: 0.977, green: 0.972, blue: 0.957) }
    private var busy: Bool { session.phase != .idle }
    private var bodyText: String { tab == .summary ? session.text.summary : session.text.transcript }
    private var motion: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("Talor").font(.custom("Didot-Italic", size: 44)).tracking(-2.5)
                Spacer()
                Picker("Audio source", selection: $session.source) {
                    ForEach(Source.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .fixedSize().labelsHidden().pickerStyle(.menu).disabled(busy)
            }
            .padding(.bottom, 29)
            HStack(spacing: 28) {
                ForEach(SheetView.allCases, id: \.self) { item in
                    Button {
                        withAnimation(motion) { tab = item }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.rawValue).font(.system(size: 14, weight: .medium))
                            ZStack {
                                Rectangle().fill(.clear)
                                if tab == item { Rectangle().fill(ink).matchedGeometryEffect(id: "tab", in: underline) }
                            }.frame(height: 2)
                        }.fixedSize(horizontal: true, vertical: false)
                    }.buttonStyle(.plain).foregroundStyle(item == tab ? ink : .secondary)
                     .accessibilityAddTraits(item == tab ? [.isSelected] : [])
                }
                Spacer()
                if !bodyText.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(bodyText, forType: .string)
                    } label: { Image(systemName: "doc.on.doc") }.buttonStyle(.plain).help("Copy " + tab.rawValue.lowercased())
                }
            }
            Divider()
            if bodyText.isEmpty {
                VStack(alignment: .leading, spacing: 11) {
                    Text(tab == .summary ? "Session summary" : session.phase == .recording ? "Listening…" : "Live transcript")
                        .font(.system(size: 35, weight: .regular, design: .serif))
                    Text(emptyMessage).font(.system(size: 14)).foregroundStyle(.secondary)
                    if !session.devices.isEmpty {
                        ForEach(session.devices, id: \.0) { device in
                            Button(device.1) { session.connect(device.0) }.buttonStyle(.bordered)
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(bodyText).textSelection(.enabled)
                            .font(.system(size: 20, weight: .regular, design: .serif)).lineSpacing(7)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 24)
                        Color.clear.frame(height: 1).id("end")
                    }.onChange(of: bodyText) { _, _ in
                        if session.phase == .recording && tab == .transcript { withAnimation(motion) { proxy.scrollTo("end") } }
                    }
                }
                if !session.devices.isEmpty {
                    ForEach(session.devices, id: \.0) { device in
                        Button(device.1) { session.connect(device.0) }.buttonStyle(.bordered)
                    }.padding(.bottom, 6)
                }
            }
            if session.muted {
                Button("Unmute pendant microphone") { session.unmute() }.padding(.bottom, 10)
            }
            Divider()
            HStack(spacing: 12) {
                Circle().fill(session.phase == .recording ? Color(red: 0.80, green: 0.29, blue: 0.20) : .secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text(session.status).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button {
                    if busy { session.stop() } else { tab = .transcript; session.start() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: busy ? "stop.fill" : "circle.fill").font(.system(size: 9))
                        Text(session.phase == .starting ? "Cancel" : busy ? "Finish" : "Start session")
                    }.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 17).padding(.vertical, 10)
                     .foregroundStyle(paper).background(ink, in: Capsule())
                }.buttonStyle(.plain).keyboardShortcut(.return, modifiers: .command).disabled(session.phase == .finishing)
            }.padding(.top, 17)
        }
        .padding(.horizontal, 36).padding(.top, 30).padding(.bottom, 23)
        .foregroundStyle(ink).background(paper.ignoresSafeArea()).animation(motion, value: session.phase)
        .onChange(of: session.phase) { old, next in
            if old == .finishing && next == .idle && !session.text.summary.isEmpty { withAnimation(motion) { tab = .summary } }
        }
    }

    private var emptyMessage: String {
        if tab == .summary { return "Finish a session to see its key points." }
        switch session.phase {
        case .idle: return "Start a session to transcribe in English."
        case .starting: return session.source == .pendant ? "Keep your pendant nearby and powered on." : "Preparing your microphone."
        case .recording: return "Your words will appear here as you speak."
        case .finishing: return "Processing the last audio."
        }
    }
}
