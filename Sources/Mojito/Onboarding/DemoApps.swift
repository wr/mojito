import SwiftUI

/// The apps in the welcome demo: familiar kinds of window, at actual size, that
/// nothing can be clicked in. What they say is in English in every language.
enum DemoApp: Equatable {
    case messages, notes, team, mail
}

/// What has happened in one of them.
struct DemoContent: Equatable {
    enum Sent: Equatable {
        case text(String)
        case gif(String)
    }

    /// In the field, insertion point at the end.
    var text = ""
    /// A GIF pasted into the field, by resource name.
    var attachment: String?
    var sent: Sent?
}

enum DemoLayout {
    static let window = CGSize(width: 508, height: 330)
    /// From the top of the stage.
    static let top: CGFloat = 22
    /// The row the window buttons are in.
    static let titleBar: CGFloat = 50
    static let fontSize: CGFloat = 13
}

struct DemoAppWindow: View {
    let app: DemoApp
    let content: DemoContent
    /// In front, with an insertion point and coloured window buttons.
    let active: Bool

    var body: some View {
        Group {
            switch app {
            case .messages: MessagesApp(content: content, active: active)
            case .notes: NotesApp(content: content, active: active)
            case .team: TeamApp(content: content, active: active)
            case .mail: MailApp(content: content, active: active)
            }
        }
        .font(.system(size: DemoLayout.fontSize))
        .lineLimit(1)
        .frame(width: DemoLayout.window.width, height: DemoLayout.window.height)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.10), lineWidth: 1))
        .overlay(shape.stroke(.black.opacity(0.22), lineWidth: 0.5))
        .shadow(color: .black.opacity(active ? 0.34 : 0.18), radius: active ? 24 : 12, y: active ? 14 : 6)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }
}

// MARK: - Shared parts

private struct WindowButtons: View {
    let active: Bool

    private static let colors = [Color(.sRGB, red: 1, green: 0.37, blue: 0.34),
                                 Color(.sRGB, red: 1, green: 0.74, blue: 0.18),
                                 Color(.sRGB, red: 0.16, green: 0.78, blue: 0.25)]

    var body: some View {
        HStack(spacing: 9) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(active ? Self.colors[index] : Color.primary.opacity(0.16))
                    .overlay(Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
                    .frame(width: 14, height: 14)
            }
        }
        .padding(.leading, 18)
        .frame(height: DemoLayout.titleBar)
    }
}

private struct Sidebar<Content: View>: View {
    let active: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowButtons(active: active)
            content
            Spacer(minLength: 0)
        }
        .frame(width: 170, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.055))
        .overlay(alignment: .trailing) { Color.primary.opacity(0.12).frame(width: 0.5) }
    }
}

private struct ToolbarGroup: View {
    let symbols: [String]

    var body: some View {
        HStack(spacing: 13) {
            ForEach(symbols, id: \.self) { Image(systemName: $0).font(.system(size: 13)) }
        }
        .foregroundStyle(.primary.opacity(0.72))
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(Capsule().fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
    }
}

private struct Monogram: View {
    let initials: String
    let colors: [Color]
    var side: CGFloat = 26
    var cornerRadius: CGFloat?

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius ?? side / 2, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .frame(width: side, height: side)
            .overlay {
                Text(verbatim: initials)
                    .font(.system(size: side * 0.40, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
    }

    static let grey = [Color(white: 0.68), Color(white: 0.50)]
}

private extension View {
    /// Keeps the end of a conversation in view, cutting off the top if it's too
    /// tall.
    func scrolledToBottom() -> some View {
        Color.clear
            .overlay(alignment: .bottomLeading) { self.fixedSize(horizontal: false, vertical: true) }
            .clipped()
    }
}

/// Typed text with the insertion point after it.
private struct TypingLine: View {
    let text: String
    let active: Bool
    var tint: Color = .accentColor
    var placeholder = ""

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: text).fixedSize()
            if active {
                InsertionPoint(tint: tint, text: text)
                    .anchorPreference(key: CaretAnchor.self, value: .bounds) { $0 }
                    .frame(width: 0)
            }
            if text.isEmpty { Text(verbatim: placeholder).foregroundStyle(.tertiary) }
        }
        .frame(height: 16)
        // What's typed and swapped in arrives at once, as it does in a real app.
        .transaction { $0.animation = nil }
    }
}

/// Steady while typing, then blinking.
private struct InsertionPoint: View {
    let tint: Color
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typed = Date.now

    var body: some View {
        TimelineView(.periodic(from: typed, by: 0.5)) { context in
            let beat = Int((context.date.timeIntervalSince(typed) / 0.5).rounded(.down))
            Capsule()
                .fill(tint)
                .frame(width: 2, height: 16)
                .opacity(reduceMotion || beat.isMultiple(of: 2) ? 1 : 0)
        }
        .onChange(of: text) { typed = .now }
    }
}

/// Where the insertion point in the front window is.
struct CaretAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

// MARK: - Messages

private struct MessagesApp: View {
    let content: DemoContent
    let active: Bool

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(active: active) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11))
                    Text(verbatim: "Search").font(.system(size: 12))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

                row("Maya", "how far away are you?", "9:41", "M", [.pink, .purple], selected: true)
                row("Climbing crew", "Theo: 7 works for me", "9:12", "CC", [.teal, .blue])
                row("Dad", "Call when you get a sec", "8:30", "D", Monogram.grey)
                row("Sam Ortiz", "You: see you Thursday", "Sun", "SO", [.orange, .red])
            }

            VStack(spacing: 0) {
                VStack(spacing: 2) {
                    Monogram(initials: "M", colors: [.pink, .purple], side: 26)
                    Text(verbatim: "Maya").font(.system(size: 11, weight: .medium))
                }
                .frame(height: DemoLayout.titleBar)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    Image(systemName: "video").font(.system(size: 14)).foregroundStyle(.secondary).padding(.trailing, 14)
                }

                thread
                composer
            }
        }
    }

    private func row(_ name: String, _ preview: String, _ time: String, _ initials: String, _ colors: [Color],
                     selected: Bool = false) -> some View {
        HStack(spacing: 7) {
            Monogram(initials: initials, colors: colors, side: 28)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    Text(verbatim: name).font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(verbatim: time).font(.system(size: 10)).opacity(0.65)
                }
                Text(verbatim: preview).font(.system(size: 11)).opacity(0.65)
            }
        }
        .foregroundStyle(selected ? Color.white : Color.primary)
        .padding(.horizontal, 7)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Self.blue : .clear))
        .padding(.horizontal, 7)
    }

    private var thread: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                Text(verbatim: "Today").fontWeight(.semibold)
                Text(verbatim: "9:41 AM")
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 5)

            bubble("got us a table by the window", mine: false)
            bubble("on my way!", mine: true).padding(.vertical, 5)
            bubble("how far away are you?", mine: false)
            if case .text(let text) = content.sent {
                VStack(alignment: .trailing, spacing: 3) {
                    bubble(text, mine: true)
                    Text(verbatim: "Delivered").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .padding(.trailing, 8)
                }
                .padding(.top, 5)
                .transition(.offset(y: 34).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .scrolledToBottom()
        .animation(.spring(duration: 0.34, bounce: 0.12), value: content.sent)
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(verbatim: text)
            .foregroundStyle(mine ? Color.white : Color.primary)
            .padding(.vertical, 6)
            .padding(.horizontal, 11)
            .padding(mine ? .trailing : .leading, 5)
            .background(BubbleShape(mine: mine).fill(mine ? AnyShapeStyle(Self.blue) : AnyShapeStyle(Color.primary.opacity(0.10))))
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(0.07)))
            HStack(spacing: 0) {
                TypingLine(text: content.text, active: active, tint: Self.blue, placeholder: "Message")
                Spacer(minLength: 0)
                Image(systemName: "face.smiling").font(.system(size: 15)).foregroundStyle(.secondary)
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(height: 28)
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private static let blue = Color(.sRGB, red: 0.04, green: 0.50, blue: 1)
}

/// A message bubble with its tail at the bottom.
private struct BubbleShape: Shape {
    let mine: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, r = min(h / 2, 14)
        var path = Path()
        path.move(to: CGPoint(x: w - 5 - r, y: h))
        path.addLine(to: CGPoint(x: r, y: h))
        path.addArc(tangent1End: CGPoint(x: 0, y: h), tangent2End: CGPoint(x: 0, y: h - r), radius: r)
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addArc(tangent1End: .zero, tangent2End: CGPoint(x: r, y: 0), radius: r)
        path.addLine(to: CGPoint(x: w - 5 - r, y: 0))
        path.addArc(tangent1End: CGPoint(x: w - 5, y: 0), tangent2End: CGPoint(x: w - 5, y: r), radius: r)
        path.addLine(to: CGPoint(x: w - 5, y: h - 9))
        path.addCurve(to: CGPoint(x: w, y: h), control1: CGPoint(x: w - 5, y: h - 2), control2: CGPoint(x: w - 1, y: h))
        path.addCurve(to: CGPoint(x: w - 10, y: h - 3), control1: CGPoint(x: w - 4, y: h + 0.5), control2: CGPoint(x: w - 8, y: h - 1))
        path.addCurve(to: CGPoint(x: w - 5 - r, y: h), control1: CGPoint(x: w - 12, y: h - 1), control2: CGPoint(x: w - 3 - r, y: h))
        path.closeSubpath()
        return mine ? path : path.applying(CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -w, y: 0))
    }
}

// MARK: - Notes

private struct NotesApp: View {
    let content: DemoContent
    let active: Bool

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(active: active) {
                Text(verbatim: "Today")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 5)
                row("App shortcuts", "9:41 AM", "Hold Shift to pick a range", selected: true)
                row("Groceries", "8:05 AM", "Limes, mint, soda water")
                Text(verbatim: "Previous 7 Days")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.top, 9)
                    .padding(.bottom, 5)
                row("Paint colors", "Sunday", "Hallway: the warmer white")
                row("Trip ideas", "Sunday", "Lisbon in the spring?")
            }

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ToolbarGroup(symbols: ["square.and.pencil"])
                    Spacer()
                    ToolbarGroup(symbols: ["textformat", "checklist", "tablecells", "paperclip"])
                    Spacer()
                    ToolbarGroup(symbols: ["square.and.arrow.up"])
                }
                .padding(.horizontal, 12)
                .frame(height: DemoLayout.titleBar)

                Text(verbatim: "Today at 9:41 AM")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 8)

                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "App shortcuts").font(.system(size: 21, weight: .bold))
                    Text(verbatim: "Hold Shift to pick a range")
                    TypingLine(text: content.text, active: active, tint: Self.amber)
                }
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ title: String, _ time: String, _ preview: String, selected: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: title).font(.system(size: 12, weight: .semibold))
            HStack(spacing: 5) {
                Text(verbatim: time)
                Text(verbatim: preview).opacity(0.6)
            }
            .font(.system(size: 11))
        }
        .foregroundStyle(selected ? Color.black.opacity(0.85) : Color.primary)
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Self.amber.opacity(0.85) : .clear))
        .padding(.horizontal, 7)
    }

    private static let amber = Color(.sRGB, red: 0.98, green: 0.76, blue: 0.18)
}

// MARK: - Team chat

private struct TeamApp: View {
    let content: DemoContent
    let active: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(verbatim: "# launch").font(.system(size: 14, weight: .bold))
                    Spacer()
                    Image(systemName: "person.2").font(.system(size: 12))
                    Text(verbatim: "12").font(.system(size: 12))
                }
                .padding(.horizontal, 14)
                .frame(height: DemoLayout.titleBar)
                Divider()

                VStack(alignment: .leading, spacing: 11) {
                    message("Priya", "9:38 AM", "PR", [.indigo, .purple]) { Text(verbatim: "review is done, we're approved") }
                    message("Theo", "9:40 AM", "TB", [.orange, .pink]) { Text(verbatim: "it's live in the store!!") }
                    if case .gif(let name) = content.sent {
                        message("You", "9:41 AM", "Y", [.teal, .green]) {
                            AnimatedGifView(url: BundledGifs.url(name), cornerRadius: 8).frame(width: 108, height: 108)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .scrolledToBottom()

                composer
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowButtons(active: active)
            HStack(spacing: 4) {
                Text(verbatim: "Juniper Studio").font(.system(size: 14, weight: .bold))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.bottom, 12)

            heading("Channels")
            ForEach(["general", "design", "launch", "random"], id: \.self) { channel in
                item(selected: channel == "launch") {
                    Text(verbatim: "#").opacity(0.7).frame(width: 12)
                    Text(verbatim: channel)
                }
            }
            heading("Direct messages").padding(.top, 10)
            ForEach(["Priya", "Theo"], id: \.self) { person in
                item(selected: false) {
                    Circle().fill(.green).frame(width: 8, height: 8).frame(width: 12)
                    Text(verbatim: person)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 160, alignment: .leading)
        .background(Color(.sRGB, red: 0.12, green: 0.20, blue: 0.27))
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.55))
            .padding(.horizontal, 14)
            .padding(.bottom, 3)
    }

    private func item(selected: Bool, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6) { content() }
            .foregroundStyle(.white.opacity(selected ? 1 : 0.75))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(selected ? 0.18 : 0)))
            .padding(.horizontal, 6)
    }

    private func message(_ name: String, _ time: String, _ initials: String, _ colors: [Color],
                         @ViewBuilder body: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Monogram(initials: initials, colors: colors, side: 32, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: name).fontWeight(.bold)
                    Text(verbatim: time).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
                body()
            }
        }
    }

    private var composer: some View {
        let filled = !content.text.isEmpty || content.attachment != nil
        return VStack(alignment: .leading, spacing: 8) {
            if let attachment = content.attachment {
                AnimatedGifView(url: BundledGifs.url(attachment), cornerRadius: 6).frame(width: 52, height: 52)
            }
            TypingLine(text: content.text, active: active, tint: .primary,
                       placeholder: content.attachment == nil ? "Message #launch" : "")
            HStack(spacing: 13) {
                ForEach(["plus", "textformat", "face.smiling", "at"], id: \.self) {
                    Image(systemName: $0).font(.system(size: 13))
                }
                Spacer()
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(filled ? Color.white : Color.secondary)
                    .frame(width: 28, height: 22)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(filled ? Color(.sRGB, red: 0, green: 0.48, blue: 0.35) : .clear))
            }
            .foregroundStyle(.secondary)
        }
        .padding(.leading, 11)
        .padding(.trailing, 6)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(shape.fill(Color(nsColor: .textBackgroundColor)))
        .overlay(shape.strokeBorder(Color.primary.opacity(0.24), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 9, style: .continuous) }
}

// MARK: - Mail

private struct MailApp: View {
    let content: DemoContent
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                WindowButtons(active: active)
                ToolbarGroup(symbols: ["paperplane"])
                Spacer()
                ToolbarGroup(symbols: ["arrowshape.turn.up.left", "paperclip"])
                ToolbarGroup(symbols: ["textformat", "face.smiling", "photo"])
            }
            .padding(.trailing, 12)

            field("To:") {
                Text(verbatim: "Sam Ortiz")
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.16)))
            }
            field("Subject:") { Text(verbatim: "Thursday") }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Hi Sam,")
                TypingLine(text: content.text, active: active).padding(.top, 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Best,")
                    Text(verbatim: "Alex")
                }
                .foregroundStyle(.secondary)
                .padding(.top, 18)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            Spacer(minLength: 0)
        }
    }

    private func field(_ label: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: label).foregroundStyle(.secondary)
            value()
            Spacer(minLength: 0)
        }
        .frame(height: 27)
        .overlay(alignment: .bottom) { Divider() }
        .padding(.horizontal, 18)
    }
}
