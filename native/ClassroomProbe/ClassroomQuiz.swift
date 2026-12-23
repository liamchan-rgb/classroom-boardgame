import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ClassroomGameCore
import MeadowWorldSupport
import MeadowClassroomSupport

/// A quiz on screen. Shown in the TV overlays (over the game, the picture book and any panel) and in the teacher's
/// preview; `attempt` is set once the teacher submits.
/// A clock the quiz card reads (the same object on the TV and in the preview).
struct QuizCountdown: Equatable {
    let read: () -> Double
    let id = UUID()
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
struct LiveQuiz: Equatable {
    enum Mode: Equatable { case personal, classwide, practice, challenge }
    var token: Int
    var index: Int
    var question: QuizQuestion
    var mode: Mode
    var player: String
    var playerName: String
    var place: String
    /// The quiz spot on the map; nil when called up anywhere.
    var node: Int?
    var start: Date
    var attempt: QuizAttempt?
    var dropName: String?
    /// Reveal line instead of the reward line (class questions: who got it right).
    var headline: String?
    /// How long the reveal stays (practice moves on quickly).
    var hold: Double?
    /// Challenge: the card's clock shows the challenge's time left (which stops while no question is being
    /// answered) instead of the question's own limit.
    var countdown: QuizCountdown?
    /// The question came up again with its options in another order: picks are mapped back for the record.
    var shuffle: QuizShuffle? = nil
    /// True when replacing an active flashcard from notes so card and dock swap cleanly without entrance animation.
    var instant: Bool = false
}

/// Shared display mode and compact drag anchor for the live quiz card on both teacher preview and TV / public window.
/// Defaults to centered on both Game and Picture Book tabs, remembers the teacher's last toggle across questions,
/// and mirrors compact drag position in real time.
@MainActor final class QuizCardLayout: ObservableObject {
    static let shared = QuizCardLayout()
    private static let compactKey = "classroom.quizCardCompact"
    private static let anchorKey = "classroom.quizCardAnchor"

    @Published var compact: Bool {
        didSet { UserDefaults.standard.set(compact, forKey: Self.compactKey) }
    }
    @Published var anchor: CGPoint {
        didSet { UserDefaults.standard.set([Double(anchor.x), Double(anchor.y)], forKey: Self.anchorKey) }
    }
    /// Latest compact card size & top safe inset reported by the visible teacher preview (in 720-pt overlay units).
    var previewCardSize: CGSize = .zero
    var previewTopInset: CGFloat = ClassroomQuizCardLayout.edgeMargin
    /// True during active dragging so preview and TV follow the pointer without spring lag.
    var isDragging = false
    private var lastKeyToggleUptime: TimeInterval = 0

    private init() {
        compact = UserDefaults.standard.bool(forKey: Self.compactKey)
        if let v = UserDefaults.standard.array(forKey: Self.anchorKey) as? [Double], v.count == 2,
           v[0].isFinite, v[1].isFinite {
            anchor = ClassroomQuizCardLayout.clampedAnchor(CGPoint(x: v[0], y: v[1]))
        } else {
            anchor = ClassroomQuizCardLayout.defaultAnchor
        }
    }

    var isDefaultAnchor: Bool {
        abs(anchor.x - ClassroomQuizCardLayout.defaultAnchor.x) < 0.01 &&
        abs(anchor.y - ClassroomQuizCardLayout.defaultAnchor.y) < 0.01
    }

    func toggleCompact() {
        isDragging = false
        compact.toggle()
    }

    /// Keyboard `Tab` toggle with a brief guard against duplicate dispatch across AppKit/UIKit key paths.
    func toggleCompactFromKey() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastKeyToggleUptime > 0.04 else { return }
        lastKeyToggleUptime = now
        toggleCompact()
    }

    func resetAnchor() {
        isDragging = false
        anchor = ClassroomQuizCardLayout.defaultAnchor
    }
}

/// Hosts the UIKit quiz card inside the SwiftUI overlays on a 720-point-high canvas, so the card looks the same on
/// the TV and in the teacher's preview.
struct QuizOverlayHost: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject private var layout = QuizCardLayout.shared
    var teacherPreview = false
    var timerTopCenter = false
    var body: some View {
        GeometryReader { g in
            if let quiz = game.quiz, g.size.height > 0 {
                let scale = g.size.height / 720
                let topInset = ClassroomQuizCardLayout.topInset(challengeActive: game.challenge != nil, timerTopCenter: timerTopCenter)
                let coordinator = game
                QuizCardRepresentable(
                    quiz: quiz,
                    compact: layout.compact,
                    anchor: layout.anchor,
                    topInset: topInset,
                    isDragging: layout.isDragging,
                    teacherPreview: teacherPreview,
                    done: { [weak coordinator] token in coordinator?.quizCardFinished(token) }
                )
                    .frame(width: g.size.width / scale, height: 720)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                    .transition(.opacity)
            }
        }
    }
}

/// Teacher-preview-only passthrough drag layer for the compact ("边看图边看题") quiz card.
/// Hits strictly inside the compact card rect (passing all clicks/drags outside through to the book or map),
/// drags live to TV & preview via direct UIKit touches (zero SwiftUI/gesture conflict on Mac Catalyst & iPadOS),
/// and double-taps to reset to top-center.
struct QuizCardDragLayer: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject private var layout = QuizCardLayout.shared
    var body: some View {
        if game.quiz != nil, layout.compact, game.quiz?.attempt == nil, !game.laser.on {
            QuizCardDragRepresentable(anchor: layout.anchor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct QuizCardDragRepresentable: UIViewRepresentable {
    let anchor: CGPoint
    func makeUIView(context: Context) -> QuizCardDragHostView { QuizCardDragHostView() }
    func updateUIView(_ view: QuizCardDragHostView, context: Context) { view.syncedAnchor = anchor }
}

final class QuizCardDragHostView: UIView {
    var syncedAnchor: CGPoint = ClassroomQuizCardLayout.defaultAnchor
    private var dragStartPoint: CGPoint?
    private var dragStartAnchor: CGPoint = ClassroomQuizCardLayout.defaultAnchor
    private var didMove = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func cardRectInSelf() -> CGRect? {
        guard bounds.height > 0 else { return nil }
        let layout = QuizCardLayout.shared
        let cardSize = layout.previewCardSize
        guard cardSize.width > 1, cardSize.height > 1 else { return nil }
        let scale = bounds.height / 720
        let canvasSize = CGSize(width: bounds.width / scale, height: 720)
        let canonical = ClassroomQuizCardLayout.compactFrame(cardSize: cardSize, in: canvasSize, anchor: layout.anchor, topInset: layout.previewTopInset)
        return CGRect(x: canonical.minX * scale, y: canonical.minY * scale, width: canonical.width * scale, height: canonical.height * scale)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let rect = cardRectInSelf() else { return false }
        return rect.insetBy(dx: -8, dy: -8).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        self.point(inside: point, with: event) ? self : nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if touch.tapCount == 2 {
            dragStartPoint = nil
            didMove = false
            KeyHostingController<EmptyView>.endEditing()
            QuizCardLayout.shared.resetAnchor()
            return
        }
        KeyHostingController<EmptyView>.endEditing()
        dragStartPoint = touch.location(in: self)
        dragStartAnchor = QuizCardLayout.shared.anchor
        didMove = false
        QuizCardLayout.shared.isDragging = true
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let start = dragStartPoint, bounds.height > 0 else { return }
        let pt = touch.location(in: self)
        let dx = pt.x - start.x, dy = pt.y - start.y
        if !didMove, hypot(dx, dy) < 2 { return }
        didMove = true
        let layout = QuizCardLayout.shared
        let scale = bounds.height / 720
        let delta = CGPoint(x: dx / scale, y: dy / scale)
        let canvasSize = CGSize(width: bounds.width / scale, height: 720)
        layout.anchor = ClassroomQuizCardLayout.draggedAnchor(
            from: dragStartAnchor,
            delta: delta,
            cardSize: layout.previewCardSize,
            in: canvasSize,
            topInset: layout.previewTopInset
        )
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        dragStartPoint = nil
        didMove = false
        QuizCardLayout.shared.isDragging = false
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        dragStartPoint = nil
        didMove = false
        QuizCardLayout.shared.isDragging = false
    }
}

/// Over the teacher's preview while an answer is showing: a tap anywhere ends the reveal (like Esc).
struct QuizRevealTapCatcher: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    var body: some View {
        if game.quiz?.attempt != nil || (game.autoChess.active && game.autoChess.quizRevealing) {
            Color.clear.contentShape(Rectangle()).onTapGesture { game.skipQuizReveal() }
        }
    }
}

private struct QuizCardRepresentable: UIViewRepresentable {
    let quiz: LiveQuiz
    let compact: Bool
    let anchor: CGPoint
    let topInset: CGFloat
    let isDragging: Bool
    let teacherPreview: Bool
    var done: (Int) -> Void
    final class Box: UIView {
        var token = -1, revealed = false
        weak var card: MeadowQuizCard?
        override func layoutSubviews() { super.layoutSubviews(); card?.frame = bounds }
    }
    func makeUIView(context: Context) -> Box { let b = Box(); b.isUserInteractionEnabled = false; b.backgroundColor = .clear; return b }
    func updateUIView(_ box: Box, context: Context) {
        let report: ((CGSize, CGFloat) -> Void)? = teacherPreview ? { [weak box] size, inset in
            guard let box, box.window != nil else { return }
            QuizCardLayout.shared.previewCardSize = size
            QuizCardLayout.shared.previewTopInset = inset
        } : nil
        if box.token != quiz.token {
            box.card?.removeFromSuperview()
            // No box.layoutIfNeeded() here: this runs inside a SwiftUI update, and laying out the box would lay out
            // the hosting view around it re-entrantly. The new card sizes itself from the box now or on its next layout.
            let who = quiz.mode == .classwide ? "全班" : quiz.playerName
            let card = MeadowQuizCard.present(
                in: box,
                question: quiz.question,
                player: who,
                place: quiz.mode == .practice ? "闪卡练习" : quiz.mode == .challenge ? "个人挑战" : quiz.place,
                start: quiz.start,
                mode: quiz.mode,
                countdown: quiz.countdown?.read,
                compact: compact,
                anchor: anchor,
                topInset: topInset,
                animated: !quiz.instant,
                onLayoutReport: report
            )
            card.layer.zPosition = 0
            box.card = card; box.token = quiz.token; box.revealed = false
            box.setNeedsLayout()
        } else if let card = box.card {
            card.onLayoutReport = report
            card.setPresentation(compact: compact, anchor: anchor, topInset: topInset, animated: !isDragging)
        }
        if let attempt = quiz.attempt, !box.revealed, let card = box.card {
            box.revealed = true
            let token = quiz.token
            card.reveal(attempt, dropName: quiz.dropName, headline: quiz.headline, hold: quiz.hold) { done(token) }
        }
    }
}

// MARK: - Docked answer panel

/// What the docked answer panel shows: the panel's view and its key handler.
struct DockContent {
    let id = UUID()
    let view: AnyView
    let onKey: ((String) -> Bool)?
}
protocol DockablePanel { func dockContent() -> DockContent }
extension KeyHostingController: DockablePanel {
    func dockContent() -> DockContent { DockContent(view: AnyView(rootView), onKey: onKey) }
}

/// Slim top strip inside the docked answer panel: one-click (or Tab) switch between centered and picture-friendly
/// compact mode, plus a quick reset when the compact card has been dragged away from top-center.
private struct QuizCardViewModeBar: View {
    @ObservedObject var layout = QuizCardLayout.shared
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                modeChip("居中大卡", icon: "rectangle.center.inset.filled", active: !layout.compact) {
                    if layout.compact { layout.toggleCompact() }
                }
                modeChip("边看图边看题", icon: "pip.enter", active: layout.compact) {
                    if !layout.compact { layout.toggleCompact() }
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.45)))

            Text("Tab")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(GameTheme.muted)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.55)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 0.75))

            Spacer(minLength: 4)

            if layout.compact {
                if !layout.isDefaultAnchor {
                    Button {
                        KeyHostingController<EmptyView>.endEditing()
                        layout.resetAnchor()
                    } label: {
                        Label("复位", systemImage: "arrow.uturn.backward")
                            .font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .foregroundStyle(GameTheme.primary)
                            .background(Capsule().fill(GameTheme.primary.opacity(0.14)))
                    }.buttonStyle(.plain)
                } else {
                    Text("可拖动避让")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GameTheme.muted)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color.white.opacity(0.32))
        .help("切换题卡显示：居中大卡 ↔ 边看图边看题（快捷键 Tab；紧凑模式可在预览画面直接拖动题卡，双击复位）")
    }

    private func modeChip(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            KeyHostingController<EmptyView>.endEditing()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption.bold())
                Text(title).font(.caption.bold()).lineLimit(1)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(active ? Color.white : GameTheme.ink)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(active ? GameTheme.primary : Color.clear))
        }.buttonStyle(.plain)
    }
}

/// Beside the teacher's preview (game or picture book tab): the panel of the question on screen. Only the tab in
/// front shows it; each place builds its own controller from the same content (the models inside are shared).
struct QuizDock: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    var book: Bool
    var body: some View {
        if let content = game.dockContent, game.bookTabActive == book {
            VStack(spacing: 0) {
                QuizCardViewModeBar()
                Divider().opacity(0.35)
                DockedPanel(content: content)
            }
            .frame(width: 480).layoutPriority(1)
            .background(GlassBackdrop())
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.5), lineWidth: 1))
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }
}

private struct DockedPanel: UIViewControllerRepresentable {
    let content: DockContent
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> KeyHostingController<AnyView> {
        context.coordinator.contentID = content.id
        let c = KeyHostingController(rootView: AnyView(content.view.id(content.id))); c.onKey = content.onKey
        c.view.backgroundColor = .clear
        return c
    }
    func updateUIViewController(_ c: KeyHostingController<AnyView>, context: Context) {
        c.onKey = content.onKey
        guard context.coordinator.contentID != content.id else { return }
        let id = content.id, view = content.view
        context.coordinator.contentID = id
        // Swap the panel on the next turn, outside this SwiftUI update: replacing the hosted root view here tore the
        // old panel's view graph down in the middle of the parent's update (SwiftUI memory corruption, crashes while
        // answering). Only the newest panel is applied when several arrive at once. Taking the keys here would also
        // make the old first responder (e.g. the notes text view) publish its edits mid-update.
        let coordinator = context.coordinator
        DispatchQueue.main.async { [weak c] in
            guard let c, coordinator.contentID == id else { return }
            c.rootView = AnyView(view.id(id))
            if c.view.window != nil && c.presentedViewController == nil { c.becomeFirstResponder() }
        }
    }
    final class Coordinator { var contentID: UUID? }
}

// MARK: - How questions are drawn

/// The teacher's way of choosing the next question (individual challenge and class questions alike), kept on this
/// device: at random from the whole course, at random from one difficulty, or picked by hand from the list.
@MainActor final class QuizDrawSettings: ObservableObject {
    enum Mode: String, CaseIterable {
        case random, difficulty, manual
        var title: String { switch self { case .random: return "全随机"; case .difficulty: return "按难度随机"; case .manual: return "老师点选" } }
        var icon: String { switch self { case .random: return "shuffle"; case .difficulty: return "star.leadinghalf.filled"; case .manual: return "hand.point.up.left.fill" } }
    }
    static let shared = QuizDrawSettings()
    @Published var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "classroom.quizDraw") ?? "") ?? .random {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "classroom.quizDraw") }
    }
    @Published var difficulty: Int = min(3, max(1, UserDefaults.standard.integer(forKey: "classroom.quizDrawLevel"))) {
        didSet { UserDefaults.standard.set(difficulty, forKey: "classroom.quizDrawLevel") }
    }
    /// nil = the teacher picks by hand.
    var draw: QuizDraw? { switch mode { case .random: return .random; case .difficulty: return .difficulty(difficulty); case .manual: return nil } }
}

/// 出题方式: 全随机 / 按难度随机 (★ ★★ ★★★, with how many questions each has) / 老师点选.
struct QuizDrawBar: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var settings = QuizDrawSettings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(QuizDrawSettings.Mode.allCases, id: \.self) { m in
                    chip(m.title, icon: m.icon, on: settings.mode == m) { settings.mode = m }
                }
            }
            if settings.mode == .difficulty {
                HStack(spacing: 6) {
                    ForEach(1...3, id: \.self) { d in
                        chip(String(repeating: "★", count: d) + " \(game.campaign?.quizPool(.difficulty(d)).count ?? 0) 题", icon: nil, on: settings.difficulty == d) { settings.difficulty = d }
                    }
                }
            }
        }
    }
    /// "从全部题里随机" / "从 ★★ 里随机".
    static func source(_ settings: QuizDrawSettings) -> String {
        settings.mode == .difficulty ? "从 " + String(repeating: "★", count: settings.difficulty) + " 里随机" : "从全部题里随机"
    }
    private func chip(_ title: String, icon: String?, on: Bool, tap: @escaping () -> Void) -> some View {
        Button { KeyHostingController<EmptyView>.endEditing(); tap() } label: {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.caption.bold()) }
                Text(title).font(.callout.weight(.semibold)).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .foregroundStyle(on ? Color.white : GameTheme.ink)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? GameTheme.primary : Color.white.opacity(0.55)))
        }.buttonStyle(.plain)
    }
}

/// 老师点选: the course's questions under difficulty tabs (or all of them). Tap a row to ask it; the eye shows the
/// whole question (options, the right answer) first.
struct QuizPicker: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    /// Whose answers mark the rows (nil = anyone in the class).
    var player: String? = nil
    var onPick: (Int) -> Void
    /// The tab last used (one for a student's challenge, one for class questions): the list is rebuilt after every
    /// question, and the teacher wants to stay on the category they were picking from.
    private static var lastTab: [Bool: Int] = [:]
    @State private var tab: Int
    @State private var open: Int?
    init(game: MeadowTeacherCoordinator, player: String? = nil, onPick: @escaping (Int) -> Void) {
        self.game = game; self.player = player; self.onPick = onPick
        _tab = State(initialValue: Self.lastTab[player == nil] ?? 0)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let c = game.campaign {
                // Tabs 0 全部, 1–3 by difficulty, 4 未考察, 5 有错 (each list worked out once per update).
                let pools = Self.pools(c, player: player)
                HStack(spacing: 6) {
                    ForEach([0, 1, 2, 3], id: \.self) { t in tabButton(t, pools[t].count) }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    ForEach([4, 5], id: \.self) { t in tabButton(t, pools[t].count) }
                    Spacer(minLength: 0)
                }
                Text("点题目即出这一题，点 👁 先预览整题；随机出题时先出未考察和有错的题").font(.caption).foregroundStyle(GameTheme.muted)
                let pool = pools[tab]
                if pool.isEmpty { Label("这一类没有题。", systemImage: "tray").foregroundStyle(GameTheme.muted) }
                let bank = c.quizBank, log = c.quizLog
                // A new tab starts at the top (a short list kept at a long list's scroll position looked empty).
                ScrollView {
                    VStack(spacing: 6) { ForEach(pool, id: \.self) { i in row(bank[i], i, log: log) } }
                }.id(tab)
            }
        }
    }
    private func tabButton(_ t: Int, _ n: Int) -> some View {
        let on = tab == t
        let title = t == 0 ? "全部" : t == 4 ? "未考察" : t == 5 ? "有错" : String(repeating: "★", count: t)
        let tint = t == 5 ? Color.red : GameTheme.primary
        return Button { tab = t; open = nil; Self.lastTab[player == nil] = t } label: {
            Text("\(title) \(n)").font(.callout.bold()).lineLimit(1).fixedSize().padding(.horizontal, 10).padding(.vertical, 6)
                .foregroundStyle(on ? Color.white : (t == 5 && n > 0 ? Color.red : GameTheme.ink))
                .background(Capsule().fill(on ? tint : Color.white.opacity(0.55)))
        }.buttonStyle(.plain)
    }
    static func pools(_ c: MeadowCampaignSession, player: String?) -> [[Int]] {
        let all = c.quizPool(.random), bank = c.quizBank
        let unasked = c.unaskedQuestions(for: player), mistaken = c.mistakenQuestions(for: player)
        return [all] + (1...3).map { d in all.filter { (bank[$0].difficulty ?? 1) == d } }
            + [all.filter { unasked.contains($0) }, all.filter { mistaken.contains($0) }]
    }
    @ViewBuilder private func row(_ q: QuizQuestion, _ i: Int, log: [QuizAttempt]) -> some View {
        let asked = log.filter { $0.question == i && $0.practice != true && (player == nil || $0.player == player) }.count
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button { KeyHostingController<EmptyView>.endEditing(); onPick(i) } label: {
                    HStack(spacing: 8) {
                        Text(String(repeating: "★", count: max(1, min(3, q.difficulty ?? 1)))).font(.caption.bold()).lineLimit(1).fixedSize().foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.12)).frame(width: 36, alignment: .leading)
                        Text(q.type.title).font(.caption.bold()).foregroundStyle(GameTheme.primary)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(GameTheme.primary.opacity(0.12)))
                        Text(q.type == .flashcard ? q.prompt : QuizReport.summary(q)).font(.callout).foregroundStyle(GameTheme.ink).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if asked > 0 { Text(player == nil ? "已出 \(asked)" : "已答 \(asked)").font(.caption2.bold()).foregroundStyle(GameTheme.muted) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button { open = open == i ? nil : i } label: { Image(systemName: open == i ? "eye.fill" : "eye") }.buttonStyle(GlassIconButtonStyle())
            }
            if open == i { QuizPreview(question: q).padding(.leading, 42) }
        }
        .padding(8).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(open == i ? 0.75 : 0.45)))
    }
}

/// A whole question as the teacher sees it before asking: options with the right one marked.
struct QuizPreview: View {
    let question: QuizQuestion
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch question.type {
            case .flashcard:
                Text("正面：\(question.prompt)").font(.callout.bold())
                Text("背面：\(question.parts.first.map { $0.options[$0.answer] } ?? "")").font(.callout).foregroundStyle(Color.green)
            case .reading:
                Text(question.passage ?? question.prompt).font(.caption).foregroundStyle(GameTheme.ink).lineLimit(8)
                ForEach(Array(question.parts.enumerated()), id: \.offset) { k, p in options(p, label: "\(k + 1). \(p.prompt ?? "")") }
            case .fill:
                Text(QuizReport.summary(question)).font(.callout.bold())
                ForEach(Array(question.parts.enumerated()), id: \.offset) { k, p in options(p, label: "（\(k + 1)）") }
            case .choice:
                Text(question.prompt).font(.callout.bold())
                options(question.parts[0], label: nil)
            }
            if let e = question.explanation { Text("解析：\(e)").font(.caption).foregroundStyle(GameTheme.muted) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func options(_ p: QuizItem, label: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let label { Text(label).font(.caption.bold()) }
            FlowRow(spacing: 6) {
                ForEach(Array(p.options.enumerated()), id: \.offset) { o, text in
                    Text("\(MeadowQuizCard.letters.indices.contains(o) ? MeadowQuizCard.letters[o] : "") \(text)\(o == p.answer ? " ✓" : "")")
                        .font(.caption.weight(o == p.answer ? .bold : .regular))
                        .foregroundStyle(o == p.answer ? Color.green : GameTheme.ink)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill((o == p.answer ? Color.green : Color.white).opacity(o == p.answer ? 0.14 : 0.5)))
                }
            }
        }
    }
}

// MARK: - Launcher (individual challenge)

/// The challenge setup: who, how questions are drawn, and for how long. Keys: 1–7 student, ⏎ start, +/- half a
/// minute, Esc close.
@MainActor final class QuizLauncherModel: ObservableObject {
    @Published var player: String?
    @Published var seconds: Int = max(10, UserDefaults.standard.integer(forKey: "classroom.challengeSeconds") == 0 ? 120 : UserDefaults.standard.integer(forKey: "classroom.challengeSeconds")) {
        didSet { UserDefaults.standard.set(seconds, forKey: "classroom.challengeSeconds") }
    }
    @Published var note: String?
}

/// Q: a timed challenge for one student on the course's questions, drawn the teacher's way.
struct QuizLauncherPanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: QuizLauncherModel
    var onStart: () -> Void
    var onClose: () -> Void

    private var campaign: MeadowCampaignSession? { game.campaign }
    private static let presets = [60, 120, 180, 300]
    @State private var timeInput = ""
    private func applyTime() {
        let text = timeInput.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        if let s = Self.seconds(text) { model.seconds = s; model.note = nil } else { model.note = "时间格式：90（秒）、1:30 或 3分" }
        timeInput = ""
    }
    /// "90" → 90 s, "1:30" → 90 s, "3分" / "3m" / "3min" → 180 s, "1分30秒" → 90 s; 10 s to 60 min. Full-width digits work.
    static func seconds(_ raw: String) -> Int? {
        let t = raw.applyingTransform(.fullwidthToHalfwidth, reverse: false)?.lowercased().replacingOccurrences(of: " ", with: "") ?? raw
        var total: Double?
        let parts = t.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]) { total = m * 60 + sec }
        else if let range = t.range(of: "分") ?? t.range(of: "min") ?? t.range(of: "m") {
            let m = Double(t[..<range.lowerBound]) ?? (t[..<range.lowerBound].isEmpty ? nil : nil)
            let rest = t[range.upperBound...].replacingOccurrences(of: "钟", with: "").replacingOccurrences(of: "in", with: "")
                .replacingOccurrences(of: "秒", with: "").replacingOccurrences(of: "s", with: "")
            if let m { total = m * 60 + (rest.isEmpty ? 0 : (Double(rest) ?? .nan)) }
        } else { total = Double(t.replacingOccurrences(of: "秒", with: "").replacingOccurrences(of: "s", with: "")) }
        guard let total, total.isFinite else { return nil }
        let whole = Int(total.rounded())
        return (10...3600).contains(whole) ? whole : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("个人挑战", systemImage: "timer").font(.title2.bold())
                Text("课程：\(QuizLibrary.shared.active ?? "未选") · \(campaign?.courseIndices.count ?? 0) 题").font(.callout).foregroundStyle(GameTheme.muted)
                Spacer()
                Button { game.openQuizBank(back: true) } label: { Label("题库", systemImage: "text.book.closed") }.buttonStyle(GlassIconButtonStyle(prominent: campaign?.quizBank.isEmpty == true))
                Button { onClose() } label: { Label("关闭", systemImage: "xmark") }.buttonStyle(GlassIconButtonStyle())
            }
            if let note = model.note { Text(note).font(.caption).foregroundStyle(note.hasPrefix("✓") ? GameTheme.primary : .red) }
            // The challenge just played can still be moved to another student or taken back.
            if game.challenge == nil, let run = game.lastChallenge, !run.ids.isEmpty, game.challengeRunUndoable {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(.orange)
                    Text("上次挑战：\(run.name) · \(run.ids.count) 条作答").font(.callout.bold())
                    Spacer()
                    ChallengeFixMenu(game: game)
                }
                .padding(10).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.12)))
            }
            if campaign == nil {
                Label("题库和作答记录存在行程里：先打开行程（电视上的绘本不会被切走）。", systemImage: "info.circle").foregroundStyle(GameTheme.muted)
                HStack {
                    Button { game.restore() } label: { Label("继续上次行程", systemImage: "arrow.clockwise.circle") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                    Text(game.message).font(.caption).foregroundStyle(GameTheme.muted).lineLimit(2)
                }
            } else {
                Text("谁来挑战").font(.headline)
                QuizPlayerChips(game: game, selected: Set([model.player].compactMap { $0 })) { model.player = $0 }
                Text("出题方式").font(.headline)
                QuizDrawBar(game: game)
                Text("挑战时间").font(.headline)
                HStack(spacing: 8) {
                    ForEach(Self.presets, id: \.self) { sec in
                        let on = model.seconds == sec
                        Button { model.seconds = sec } label: {
                            Text(ClassTimerModel.label(Double(sec))).font(.body.bold()).padding(.horizontal, 14).padding(.vertical, 8)
                                .foregroundStyle(on ? Color.white : GameTheme.ink)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? GameTheme.primary : Color.white.opacity(0.55)))
                        }.buttonStyle(.plain)
                    }
                    Button { model.seconds = max(10, model.seconds - 30) } label: { Image(systemName: "minus") }.buttonStyle(GlassIconButtonStyle())
                    // Any time typed in: 90 (seconds), 1:30, 3分 / 3m (minutes); applied on ⏎ or when the field is left.
                    ClassroomTextField(placeholder: ClassTimerModel.label(Double(model.seconds)), text: $timeInput, limit: 8, keyboard: .numbersAndPunctuation,
                                       alignment: .center, onSubmit: { applyTime() }, onEndEditing: { applyTime() })
                        .frame(width: 84, height: 36)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.7)))
                        .help("输入挑战时间：90 = 90 秒，1:30 = 1 分 30 秒，3分 = 3 分钟；回车确认")
                    Button { model.seconds = min(3600, model.seconds + 30) } label: { Image(systemName: "plus") }.buttonStyle(GlassIconButtonStyle())
                    Spacer()
                    Button { onStart() } label: { Label("开始挑战 (⏎)", systemImage: "play.fill") }
                        .buttonStyle(GlassIconButtonStyle(prominent: true))
                        .disabled(model.player == nil || campaign?.courseIndices.isEmpty != false)
                }
                Text("开始后电视倒计时。全随机、按难度随机：答完自动抽下一题（这位同学没答过的优先，都答过才会重复；重复的选择题、填空题会打乱选项）；老师点选：每题从题单里点。学生口头作答你录入，选好即揭晓并按难度发奖，时间到即停。时间可点预设、±30 秒或直接输入（90、1:30、3分）。计时只在题目出好、等学生作答时走，选题、动画和揭晓答案时暂停。键盘：1–7 换人，+/− 调时间，回车开始。").font(.caption).foregroundStyle(GameTheme.muted)
            }
        }
        .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
        .onChange(of: game.campaign == nil) { _, none in if !none, model.player == nil { model.player = game.campaign?.selectedPlayerID } }
    }
}

/// 选错人了: move the challenge's answers (and their rewards) to the right student, or take them all back.
struct ChallengeFixMenu: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    var prominent = false
    var body: some View {
        if let run = game.lastChallenge {
            Menu {
                Section("\(run.name) · \(run.ids.count) 条作答") {
                    ForEach(game.seatOrderedPlayers.filter { $0.id != run.player && !$0.host }, id: \.id) { u in
                        Button { game.moveChallengeRun(to: u.id) } label: { Label("改给 \(u.shortName)（奖励一起转过去）", systemImage: "arrow.right.circle") }
                    }
                }
                Button(role: .destructive) { game.undoChallengeRun() } label: { Label("撤销这次挑战（作答和奖励全部收回）", systemImage: "arrow.uturn.backward") }
            } label: { Label("选错人了", systemImage: "person.crop.circle.badge.exclamationmark") }
            .buttonStyle(GlassIconButtonStyle(tint: .orange, prominent: prominent))
            .disabled(!game.challengeRunUndoable && !run.ids.isEmpty)
        }
    }
}

// MARK: - Timed challenge

@MainActor final class ChallengeModel: ObservableObject {
    /// picking: between questions, the teacher chooses (老师点选, or a draw that found nothing).
    enum Phase: Equatable { case picking, question, finished }
    /// Who answers (changed by 改给… when the wrong student was picked).
    @Published var player: String
    @Published var name: String
    let seconds: Int
    /// Time left when the clock last stopped, and since when it runs (nil = stopped). It runs only while a
    /// question is up and not yet answered: not while choosing, during the card's entrance or the answer's reveal.
    private var banked: Double
    private(set) var runningSince: Date?
    @Published var phase: Phase = .picking
    @Published var right = 0
    @Published var answered = 0
    @Published var coins = 0
    @Published var score = 0
    @Published var note: String?
    /// The answer being marked (question phase).
    @Published var draft: QuizAnswerDraft?
    var questionStart = Date()
    init(player: String, name: String, seconds: Int) {
        self.player = player; self.name = name; self.seconds = seconds; banked = Double(seconds)
    }
    var remaining: Double { max(0, banked - (runningSince.map { Date().timeIntervalSince($0) } ?? 0)) }
    var running: Bool { runningSince != nil }
    func resume() { guard runningSince == nil, remaining > 0 else { return }; runningSince = Date(); objectWillChange.send() }
    func pause() { guard runningSince != nil else { return }; banked = remaining; runningSince = nil; objectWillChange.send() }
}

/// Teacher side of a challenge: the question's answer (picked = revealed and paid), then the next question the
/// chosen way; Esc ends early.
struct ChallengePanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: ChallengeModel
    @ObservedObject var settings = QuizDrawSettings.shared
    var onAsk: (Int) -> Void
    var onNext: () -> Void
    var onSkip: () -> Void
    var onSubmit: () -> Void
    var onEnd: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.title2).foregroundStyle(GameTheme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(model.name) · 个人挑战").font(.title3.bold())
                    Text("答对 \(model.right)/\(model.answered) · +\(model.coins) 金币 · +\(model.score) 积分").font(.caption).foregroundStyle(GameTheme.muted)
                }
                Spacer()
                TimelineView(.periodic(from: .timelineAnchor, by: 0.25)) { _ in
                    let left = model.remaining
                    HStack(spacing: 4) {
                        if model.phase != .finished && !model.running { Image(systemName: "pause.circle.fill").font(.title3).foregroundStyle(GameTheme.muted) }
                        Text(model.phase == .finished ? "结束" : ClassTimerModel.label(left)).font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(left <= 10 ? Color.orange : model.running ? GameTheme.ink : GameTheme.muted)
                    }.help("计时只在题目出好、等学生作答时走；选题、动画和揭晓答案时暂停")
                }
                if model.phase != .finished { ChallengeFixMenu(game: game) }
                Button { onEnd() } label: { Label(model.phase == .finished ? "关闭 (Esc)" : "结束 (Esc)", systemImage: "stop.circle") }.buttonStyle(GlassIconButtonStyle())
            }
            if model.phase != .finished { QuizDrawBar(game: game) }
            if let note = model.note { Text(note).font(.callout.bold()).foregroundStyle(.orange) }
            switch model.phase {
            case .picking:
                if settings.mode == .manual {
                    QuizPicker(game: game, player: model.player, onPick: onAsk)
                } else {
                    HStack {
                        Text(QuizDrawBar.source(settings) + "出下一题").font(.headline)
                        Spacer()
                        Button { onNext() } label: { Label("出下一题 (⏎)", systemImage: "arrow.right.circle.fill") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                    }
                }
            case .question:
                if let draft = model.draft {
                    ScrollView { QuizAnswerRows(draft: draft) }
                    HStack {
                        Button { onSkip() } label: { Label(settings.mode == .manual ? "重新选题 (空格)" : "换一题 (空格)", systemImage: "arrow.triangle.2.circlepath") }.buttonStyle(GlassIconButtonStyle())
                        Spacer()
                        Text("选好答案即揭晓并发奖").font(.caption).foregroundStyle(GameTheme.muted)
                        Button { onSubmit() } label: { Label("提交 (⏎)", systemImage: "checkmark.seal.fill") }.buttonStyle(GlassIconButtonStyle())
                    }
                }
            case .finished:
                VStack(alignment: .leading, spacing: 6) {
                    Text("挑战结束").font(.title2.bold())
                    Text("答对 \(model.right)/\(model.answered) 题 · 获得 \(model.coins) 金币、\(model.score) 积分").font(.title3)
                }
            }
            Text("键盘：作答时 D 对 C 错（闪卡）或 A–H 选项、0 不会，选好即揭晓并发奖（填了“其他答案”时按回车）；Tab 切换边看图；空格换一题；等下一题时回车出题、1/2/3 按该难度出、R 全随机出；Esc 结束。时间到时正在答的这题不计。").font(.caption).foregroundStyle(GameTheme.muted)
        }
        .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
        // Switching to 老师点选 while a question is up opens the list at once (not only on the next question).
        .onChange(of: settings.mode) { _, mode in if mode == .manual { game.challengeShowList() } }
    }
}

/// On the TV during a challenge: a banner with the time left and the score; at the end, the result.
struct ChallengeOverlay: View {
    @ObservedObject var model: ChallengeModel
    let unit: CGFloat
    var body: some View {
        VStack(spacing: 18 * unit) {
            TimelineView(.periodic(from: .timelineAnchor, by: 0.25)) { _ in
                let left = model.remaining
                HStack(spacing: 14 * unit) {
                    Image(systemName: "timer").font(.system(size: 26 * unit, weight: .bold))
                    Text(model.name).font(.system(size: 26 * unit, weight: .heavy, design: .rounded))
                    Text(model.phase == .finished ? "结束" : ClassTimerModel.label(left)).font(.system(size: 34 * unit, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(model.phase != .finished && left <= 10 ? Color.orange : Color.white)
                    Text("✓ \(model.right)/\(model.answered)  +\(model.coins)").font(.system(size: 22 * unit, weight: .bold, design: .rounded)).monospacedDigit()
                }
                .foregroundStyle(.white).padding(.horizontal, 24 * unit).padding(.vertical, 10 * unit)
                .background(Capsule().fill(Color(red: 0.09, green: 0.35, blue: 0.45).opacity(0.9)))
                .overlay(Capsule().stroke(.white.opacity(0.4), lineWidth: 1.5 * unit))
            }
            .padding(.top, 14 * unit)
            if model.phase == .finished {
                VStack(spacing: 10 * unit) {
                    Text("挑战结束").font(.system(size: 40 * unit, weight: .heavy, design: .rounded))
                    Text("\(model.name) 答对 \(model.right)/\(model.answered) 题").font(.system(size: 30 * unit, weight: .bold, design: .rounded))
                    Text("+\(model.coins) 金币 · +\(model.score) 积分").font(.system(size: 26 * unit, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 0.74, green: 0.52, blue: 0.12))
                }
                .foregroundStyle(GameTheme.ink).padding(36 * unit)
                .background(RoundedRectangle(cornerRadius: 28 * unit, style: .continuous).fill(Color.white.opacity(0.92)))
                .padding(.top, 80 * unit)
            }
            Spacer()
        }.frame(maxWidth: .infinity)
    }
}

/// Students as chips with their number key; `selected` lights up.
struct QuizPlayerChips: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    let selected: Set<String>
    var marks: [String: String] = [:]
    var badges: [String: QuizResponseKind] = [:]
    var tap: (String) -> Void
    var body: some View {
        // In seat-number order (the numbers the teacher set by long-pressing), so 1, 2, 3… read left to right.
        FlowRow(spacing: 8) {
            ForEach(game.seatOrderedPlayers, id: \.id) { u in
                let on = selected.contains(u.id)
                Button { KeyHostingController<EmptyView>.endEditing(); tap(u.id) } label: {
                    HStack(spacing: 6) {
                        Text("\(game.seatNumber(u.id))").font(.caption.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(Circle().fill(on ? Color.white.opacity(0.3) : GameTheme.primary))
                        Text(u.shortName).font(.body.weight(.semibold))
                        if let badge = badges[u.id] {
                            Text(badge.title)
                                .font(.system(size: 10, weight: .heavy))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .foregroundStyle(badge == .first ? Color.white : (on ? Color.white : GameTheme.primary))
                                .background(Capsule().fill(badge == .first ? Color.orange : (on ? Color.white.opacity(0.25) : GameTheme.primary.opacity(0.14))))
                        }
                        if let m = marks[u.id] { Text(m).font(.caption.bold()) }
                    }.padding(.horizontal, 12).padding(.vertical, 7)
                    .foregroundStyle(on ? Color.white : GameTheme.ink)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? GameTheme.primary : Color.white.opacity(0.55)))
                }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Class question (the teacher hands out rewards)

/// One question to the whole class. Pick who answered (1–7, several at once), what they said (A–H; 0 不会),
/// ⏎ sends: right → the reward and a "答对" record, wrong → the participation prize and "答错"; the TV reveals the
/// answer at the same moment. Esc reveals without sending.
@MainActor final class ClassQuizModel: ObservableObject {
    @Published var players = Set<String>()
    /// Tap/input order of individually picked students in `players`.
    @Published var playerOrder: [String] = []
    /// Students picked via 全选 (treated as bulk 共答, never 首答).
    @Published var bulkPlayerIDs = Set<String>()
    @Published var sent: [(name: String, right: Bool, coins: Int)] = []
    @Published var note: String?
    /// Questions with one set of options (choice, one-blank fill): each student's own answer (option index as
    /// shown; -1 = 不会), so everyone is marked on what they said.
    @Published var choices: [String: Int] = [:]
    /// Tap/input order of individually marked students in `choices`.
    @Published var choiceOrder: [String] = []
    /// Students whose current choice came from 全选 / 全班对 / 都对 (always 共答, never 首答).
    @Published var bulkChoiceStudents = Set<String>()

    func togglePlayer(_ id: String) {
        if players.contains(id) {
            players.remove(id)
            playerOrder.removeAll { $0 == id }
            bulkPlayerIDs.remove(id)
        } else {
            players.insert(id)
            playerOrder.removeAll { $0 == id }
            playerOrder.append(id)
            bulkPlayerIDs.remove(id)
        }
        note = nil
    }

    func selectAll(_ everyone: Set<String>) {
        if players == everyone {
            players = []
            playerOrder = []
            bulkPlayerIDs = []
        } else {
            players = everyone
            playerOrder = []
            bulkPlayerIDs = everyone
        }
        note = nil
    }

    func clearSelection() {
        players = []
        playerOrder = []
        bulkPlayerIDs = []
    }

    func setChoice(_ id: String, option: Int?, bulk: Bool = false) {
        guard let option else {
            choices.removeValue(forKey: id)
            choiceOrder.removeAll { $0 == id }
            bulkChoiceStudents.remove(id)
            note = nil
            return
        }
        choices[id] = option
        if bulk {
            choiceOrder.removeAll { $0 == id }
            bulkChoiceStudents.insert(id)
        } else {
            bulkChoiceStudents.remove(id)
            choiceOrder.removeAll { $0 == id }
            choiceOrder.append(id)
        }
        note = nil
    }

    func setBulkChoices(_ ids: [String], option: Int) {
        for id in ids { setChoice(id, option: option, bulk: true) }
        clearSelection()
    }

    func clearAllChoices() {
        choices = [:]
        choiceOrder = []
        bulkChoiceStudents = []
        clearSelection()
    }

    /// The students picked (1–7) take this answer in their exact input order; bulk-selected students stay 共答.
    func assign(_ option: Int) {
        guard !players.isEmpty else { note = "先按 1–7 选同学，再按他们的答案。"; return }
        let ordered = playerOrder.filter { players.contains($0) && !bulkPlayerIDs.contains($0) }
        for id in ordered { setChoice(id, option: option, bulk: false) }
        for id in players where bulkPlayerIDs.contains(id) { setChoice(id, option: option, bulk: true) }
        clearSelection()
    }

    func clearPicked() {
        for id in players { setChoice(id, option: nil) }
        clearSelection()
    }

    /// Non-bulk students who answered correctly, in exact tap/input order.
    func orderedCorrectIDs(for q: QuizQuestion) -> [String] {
        choiceOrder.filter { id in
            guard let choice = choices[id], !bulkChoiceStudents.contains(id) else { return false }
            return Self.isRightChoice(choice, for: q)
        }
    }

    func firstCorrectID(for q: QuizQuestion) -> String? {
        guard !sent.contains(where: \.right) else { return nil }
        return orderedCorrectIDs(for: q).first
    }

    func responseBadge(for id: String, question q: QuizQuestion) -> QuizResponseKind? {
        guard let choice = choices[id], Self.isRightChoice(choice, for: q) else { return nil }
        return id == firstCorrectID(for: q) ? .first : .together
    }

    /// Individually picked students in `players`, in exact tap/input order (empty when all were bulk-selected).
    var orderedSelectedPlayers: [String] {
        playerOrder.filter { players.contains($0) && !bulkPlayerIDs.contains($0) }
    }

    func selectedBadges(allRight: Bool) -> [String: QuizResponseKind] {
        guard allRight else { return [:] }
        let firstID = sent.contains(where: \.right) ? nil : orderedSelectedPlayers.first
        var out: [String: QuizResponseKind] = [:]
        for id in players { out[id] = (id == firstID ? .first : .together) }
        return out
    }
    /// Whether this question takes a per-student multiple-choice/fill option (A–H / 不会).
    static func isChoicePerStudent(_ q: QuizQuestion) -> Bool { q.type != .flashcard && q.parts.count == 1 && q.parts[0].options.count >= 2 }
    /// Whether this question is a flashcard that can be marked right/wrong independently per student.
    static func isFlashcardPerStudent(_ q: QuizQuestion) -> Bool { q.type == .flashcard && q.parts.count == 1 && !q.parts[0].options.isEmpty }
    /// Whether the panel uses per-student marking (choice, single-blank fill, flashcard, or any Arena duel question).
    static func perStudent(_ q: QuizQuestion, arena: Bool = false) -> Bool { isChoicePerStudent(q) || isFlashcardPerStudent(q) || arena }
    static func isRightChoice(_ choice: Int, for q: QuizQuestion) -> Bool {
        isChoicePerStudent(q) ? choice == q.parts[0].answer : choice >= 0
    }
}

/// Helper to put active Arena duelists or current Race side members at the top of per-student class grids.
@MainActor private func miniGameOrderedStudents(for game: MeadowTeacherCoordinator) -> [GameUnit] {
    let all = game.seatOrderedPlayers.filter { !$0.host }
    if let a = game.miniGame?.arena {
        let front = [a.champion, a.challenger].compactMap { id in all.first { $0.id == id } }
        let rest = all.filter { $0.id != a.champion && $0.id != a.challenger }
        return front + rest
    }
    if let side = game.miniGame?.race?.current {
        let active = Set(side.members)
        return all.filter { active.contains($0.id) } + all.filter { !active.contains($0.id) }
    }
    return all
}

@MainActor private func miniGameRoleBadge(for id: String, game: MeadowTeacherCoordinator) -> (text: String, tint: Color)? {
    if let a = game.miniGame?.arena {
        if id == a.champion { return ("擂主", Color(red: 0.85, green: 0.58, blue: 0.12)) }
        if id == a.challenger { return ("挑战", .orange) }
    }
    if let side = game.miniGame?.race?.current, side.members.contains(id) {
        return ("本轮", GameTheme.primary)
    }
    return nil
}

/// Each student's own answer to a class question with one set of options: a row per student with the options to
/// tap (A, B, C…, 不会); the right one is marked for the teacher only.
struct ClassChoiceGrid: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: ClassQuizModel
    let question: QuizQuestion
    private static let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
    var body: some View {
        let part = question.parts[0]
        VStack(alignment: .leading, spacing: 8) {
            Text(question.type == .fill ? question.prompt.replacingOccurrences(of: #"\{\{(\d+)\}\}"#, with: "（$1）", options: .regularExpression) : question.prompt)
                .font(.headline).foregroundStyle(GameTheme.ink)
            FlowRow(spacing: 6) {
                ForEach(part.options.indices, id: \.self) { k in
                    HStack(spacing: 4) {
                        Text(Self.letters[min(k, 7)]).font(.caption.bold()).foregroundStyle(.white).frame(width: 20, height: 20).background(Circle().fill(GameTheme.primary))
                        Text(part.options[k]).font(.callout)
                        if k == part.answer { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Color.green) }
                    }.padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(Color.white.opacity(0.55)))
                }
            }
            Text("每人的答案（点选，或按 1–7 选人再按 A–\(Self.letters[min(part.options.count, 8) - 1])，0 不会）").font(.caption.bold()).foregroundStyle(GameTheme.muted)
            ForEach(miniGameOrderedStudents(for: game), id: \.id) { u in
                let picked = model.players.contains(u.id), choice = model.choices[u.id]
                let badge = miniGameRoleBadge(for: u.id, game: game)
                let speed = model.responseBadge(for: u.id, question: question)
                HStack(spacing: 6) {
                    Button { model.togglePlayer(u.id) } label: {
                        HStack(spacing: 5) {
                            Text("\(game.seatNumber(u.id))").font(.caption.bold()).foregroundStyle(.white).frame(width: 20, height: 20)
                                .background(Circle().fill(picked ? Color.white.opacity(0.3) : GameTheme.primary))
                            Text(u.shortName).font(.callout.weight(.semibold)).lineLimit(1)
                            if let speed {
                                responseBadgeView(speed)
                            }
                            if let badge {
                                Text(badge.text).font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(badge.tint))
                            }
                        }.frame(minWidth: 112, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5)
                        .foregroundStyle(picked ? Color.white : GameTheme.ink)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(picked ? GameTheme.primary : Color.white.opacity(0.5)))
                    }.buttonStyle(.plain)
                    ForEach(part.options.indices, id: \.self) { k in option(Self.letters[min(k, 7)], on: choice == k, right: k == part.answer) { model.setChoice(u.id, option: choice == k ? nil : k) } }
                    option("不会", on: choice == -1, right: false) { model.setChoice(u.id, option: choice == -1 ? nil : -1) }
                    Spacer(minLength: 0)
                }
            }
        }
    }
    private func responseBadgeView(_ kind: QuizResponseKind) -> some View {
        Text(kind.title)
            .font(.system(size: 10, weight: .heavy))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .foregroundStyle(kind == .first ? Color.white : Color(red: 0.08, green: 0.42, blue: 0.52))
            .background(Capsule().fill(kind == .first ? Color.orange : Color(red: 0.08, green: 0.42, blue: 0.52).opacity(0.14)))
    }
    private func option(_ title: String, on: Bool, right: Bool, tap: @escaping () -> Void) -> some View {
        Button { KeyHostingController<EmptyView>.endEditing(); tap() } label: {
            Text(title).font(.callout.bold()).frame(minWidth: 30).padding(.horizontal, 6).padding(.vertical, 5)
                .foregroundStyle(on ? Color.white : GameTheme.ink)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? (right ? Color.green : Color.orange) : Color.white.opacity(0.55)))
        }.buttonStyle(.plain)
    }
}

/// Independent right/wrong marking per student for classwide flashcards (and multi-part Arena duels).
struct ClassFlashcardGrid: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: ClassQuizModel
    let question: QuizQuestion
    @State private var showOthers = false
    private var rightCode: Int { question.parts.first?.answer ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if question.type == .flashcard, let part = question.parts.first, part.options.indices.contains(part.answer) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("正面：\(question.prompt)").font(.title3.bold()).foregroundStyle(GameTheme.ink)
                    Text("背面：\(part.options[part.answer])").font(.title3.bold()).foregroundStyle(GameTheme.primary)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            } else {
                QuizPreview(question: question)
                    .padding(10).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            }

            if let arena = game.miniGame?.arena {
                let all = game.seatOrderedPlayers.filter { !$0.host }
                let duelists = [arena.champion, arena.challenger].compactMap { id in all.first { $0.id == id } }
                let spectators = all.filter { $0.id != arena.champion && $0.id != arena.challenger }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("擂台双人独立记分", systemImage: "crown.fill").font(.subheadline.bold()).foregroundStyle(.orange)
                        Spacer()
                        quickButton("都对", tint: .green) {
                            model.setBulkChoices(duelists.map(\.id), option: rightCode)
                        }
                        quickButton("都错", tint: .red) {
                            model.setBulkChoices(duelists.map(\.id), option: -1)
                        }
                    }
                    ForEach(duelists, id: \.id) { u in studentRow(u) }
                    let markedChamp = model.choices[arena.champion] != nil
                    let markedChal = model.choices[arena.challenger] != nil
                    if markedChamp != markedChal {
                        Text("提示：还有一位对战同学未标记，未标记的一方提交时将按未答对处理。")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.orange.opacity(0.35), lineWidth: 1))

                if !spectators.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Button { showOthers.toggle() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: showOthers ? "chevron.down" : "chevron.right").font(.caption.bold())
                                Text("其他同学（可选，\(spectators.count) 人）").font(.caption.bold())
                                Spacer()
                            }
                            .foregroundStyle(GameTheme.muted)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if showOthers {
                            ForEach(spectators, id: \.id) { u in studentRow(u) }
                        }
                    }
                }
            } else {
                let students = miniGameOrderedStudents(for: game)
                HStack(spacing: 6) {
                    Text("每人的对错（点按钮，或 1–7 再按 D/C）").font(.caption.bold()).foregroundStyle(GameTheme.muted).lineLimit(1)
                    Spacer(minLength: 4)
                    quickButton("全班对", tint: .green) {
                        model.setBulkChoices(students.map(\.id), option: rightCode)
                    }
                    quickButton("全班错", tint: .red) {
                        model.setBulkChoices(students.map(\.id), option: -1)
                    }
                    if !model.choices.isEmpty {
                        quickButton("清空", tint: GameTheme.muted) { model.clearAllChoices() }
                    }
                }
                ForEach(students, id: \.id) { u in studentRow(u) }
            }
        }
    }

    private func studentRow(_ u: GameUnit) -> some View {
        let picked = model.players.contains(u.id)
        let choice = model.choices[u.id]
        let isRight = choice != nil && choice! >= 0
        let isWrong = choice == -1
        let badge = miniGameRoleBadge(for: u.id, game: game)
        let speed = model.responseBadge(for: u.id, question: question)
        return HStack(spacing: 8) {
            Button { model.togglePlayer(u.id) } label: {
                HStack(spacing: 5) {
                    Text("\(game.seatNumber(u.id))").font(.caption.bold()).foregroundStyle(.white).frame(width: 20, height: 20)
                        .background(Circle().fill(picked ? Color.white.opacity(0.3) : GameTheme.primary))
                    Text(u.shortName).font(.callout.weight(.semibold)).lineLimit(1)
                    if let speed {
                        Text(speed.title)
                            .font(.system(size: 10, weight: .heavy))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .foregroundStyle(speed == .first ? Color.white : Color(red: 0.08, green: 0.42, blue: 0.52))
                            .background(Capsule().fill(speed == .first ? Color.orange : Color(red: 0.08, green: 0.42, blue: 0.52).opacity(0.14)))
                    }
                    if let badge {
                        Text(badge.text).font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(badge.tint))
                    }
                }.frame(minWidth: 120, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 6)
                .foregroundStyle(picked ? Color.white : GameTheme.ink)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(picked ? GameTheme.primary : Color.white.opacity(0.55)))
            }.buttonStyle(.plain)

            Button {
                KeyHostingController<EmptyView>.endEditing()
                model.setChoice(u.id, option: isRight ? nil : rightCode)
            } label: {
                Label("对", systemImage: "checkmark.circle.fill")
                    .font(.callout.bold()).padding(.horizontal, 14).padding(.vertical, 6)
                    .foregroundStyle(isRight ? Color.white : Color.green)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isRight ? Color.green : Color.green.opacity(0.14)))
            }.buttonStyle(.plain)

            Button {
                KeyHostingController<EmptyView>.endEditing()
                model.setChoice(u.id, option: isWrong ? nil : -1)
            } label: {
                Label("错", systemImage: "xmark.circle.fill")
                    .font(.callout.bold()).padding(.horizontal, 14).padding(.vertical, 6)
                    .foregroundStyle(isWrong ? Color.white : Color.red)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isWrong ? Color.red : Color.red.opacity(0.14)))
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
        }
    }

    private func quickButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button { KeyHostingController<EmptyView>.endEditing(); action() } label: {
            Text(title).font(.caption.bold()).foregroundStyle(tint)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.14)))
        }.buttonStyle(.plain)
    }
}

struct ClassQuizPanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: ClassQuizModel
    @ObservedObject var draft: QuizAnswerDraft
    @ObservedObject var reward: QuizManualReward
    let start: Date
    var onSend: () -> Void
    var onEnd: () -> Void
    var onOther: () -> Void
    var body: some View {
        let isArena = game.miniGame?.kind == .arena
        let useChoiceGrid = ClassQuizModel.isChoicePerStudent(draft.question)
        let usePerStudent = ClassQuizModel.perStudent(draft.question, arena: isArena)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person.3.fill").font(.title2).foregroundStyle(GameTheme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("全班题").font(.title3.bold())
                    Text("\(draft.question.type.title) \(MeadowQuizCard.stars(draft.question)) · 老师发奖").font(.caption).foregroundStyle(GameTheme.muted)
                }
                Spacer()
                Button { game.selectAllClassQuizPlayers() } label: { Label(!useChoiceGrid && (draft.question.type == .flashcard || game.miniGame?.kind == .arena) ? "全选 (A)" : "全选 (⇧A)", systemImage: "person.3.sequence.fill") }.buttonStyle(GlassIconButtonStyle())
                if model.sent.isEmpty { Button { onOther() } label: { Label(QuizDrawSettings.shared.mode == .manual ? "重新选题 (空格)" : "换一题 (空格)", systemImage: "arrow.triangle.2.circlepath") }.buttonStyle(GlassIconButtonStyle()) }
                TimelineView(.periodic(from: .timelineAnchor, by: 1)) { context in
                    Text("\(Int(context.date.timeIntervalSince(start)))s").font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(GameTheme.muted)
                }
            }
            // Everything between the header and the send row scrolls, so on a short dock (iPad) the question and
            // the students stay reachable; the student list comes first.
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // The choice grid already lists the question and its options.
                    if !useChoiceGrid { teacherQuestionLine }
                    if useChoiceGrid {
                        ClassChoiceGrid(game: game, model: model, question: draft.question)
                    } else if usePerStudent {
                        ClassFlashcardGrid(game: game, model: model, question: draft.question)
                    } else {
                        Text("谁回答了（1–7，可多选）").font(.headline)
                        QuizPlayerChips(game: game, selected: model.players, marks: marks, badges: model.selectedBadges(allRight: draft.allRight)) { id in
                            model.togglePlayer(id)
                        }
                        QuizAnswerRows(draft: draft)
                    }
                    if !model.sent.isEmpty {
                        FlowRow(spacing: 6) {
                            ForEach(Array(model.sent.enumerated()), id: \.offset) { _, s in
                                Text("\(s.right ? "✓" : "✗") \(s.name) +\(s.coins)").font(.caption.bold())
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .foregroundStyle(s.right ? Color.green : Color.red)
                                    .background(Capsule().fill((s.right ? Color.green : Color.red).opacity(0.12)))
                            }
                        }
                    }
                    QuizRewardFields(reward: reward)
                    if model.sent.isEmpty { QuizDrawBar(game: game) }
                    keyboardHint(useChoiceGrid: useChoiceGrid, usePerStudent: usePerStudent)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.layoutPriority(1)
            if let note = model.note { Text(note).font(.caption).foregroundStyle(.red) }
            HStack {
                Button { onEnd() } label: { Label("只揭晓 (Esc)", systemImage: "eye") }.buttonStyle(GlassIconButtonStyle())
                Spacer()
                if usePerStudent {
                    let right = model.choices.values.filter { ClassQuizModel.isRightChoice($0, for: draft.question) }.count
                    let firstName = model.firstCorrectID(for: draft.question).flatMap { game.campaign?.engine.state.units[$0]?.shortName }
                    let firstText = firstName.map { " · 首答：\($0) (+\(QuizRewards.firstCorrectBonusCoins)币+\(QuizRewards.firstCorrectBonusPoints)分)" } ?? (right > 0 ? " · 共答" : "")
                    Text(model.choices.isEmpty ? (useChoiceGrid ? "先记每人的答案" : "先记每人的对错") : "\(model.choices.count) 人作答 · \(right) 人答对\(firstText)")
                        .font(.callout.bold()).foregroundStyle(right > 0 ? Color.green : GameTheme.muted).lineLimit(1)
                    Button { onSend() } label: { Label("揭晓并发奖 (⏎)", systemImage: "paperplane.fill") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                        .disabled(model.choices.isEmpty)
                } else {
                    let right = draft.allRight
                    let firstName = right && !model.sent.contains(where: \.right) ? model.orderedSelectedPlayers.first.flatMap { game.campaign?.engine.state.units[$0]?.shortName } : nil
                    let firstText = firstName.map { " · 首答：\($0) (+\(QuizRewards.firstCorrectBonusCoins)币+\(QuizRewards.firstCorrectBonusPoints)分)" } ?? (right ? " · 共答" : "")
                    Text(model.players.isEmpty ? "先选人" : "\(model.players.count) 人 · \(right ? "答对 " + reward.question.rewardLine + firstText : "答错 · 参与奖 +\(reward.participationCoins)")")
                        .font(.callout.bold()).foregroundStyle(right ? Color.green : GameTheme.muted).lineLimit(1)
                    Button { onSend() } label: { Label("揭晓并发奖 (⏎)", systemImage: "paperplane.fill") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                        .disabled(model.players.isEmpty || draft.answered == 0)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
    }
    /// The question and its right answer, for the teacher only (the TV card shows the question).
    private var teacherQuestionLine: some View {
        let q = draft.question
        let prompt = q.type == .fill ? q.prompt.replacingOccurrences(of: #"\{\{(\d+)\}\}"#, with: "（$1）", options: .regularExpression) : q.prompt
        let answers = q.parts.map { $0.options.indices.contains($0.answer) ? $0.options[$0.answer] : "" }.filter { !$0.isEmpty }
        return VStack(alignment: .leading, spacing: 4) {
            Text(prompt).font(.headline).foregroundStyle(GameTheme.ink).lineLimit(q.type == .reading ? 3 : 2)
            if !answers.isEmpty {
                Label(answers.joined(separator: "  ·  "), systemImage: "checkmark.circle.fill")
                    .font(.callout.bold()).foregroundStyle(Color.green).lineLimit(2)
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
    }
    private func keyboardHint(useChoiceGrid: Bool, usePerStudent: Bool) -> some View {
        Text(useChoiceGrid
                 ? "键盘：1–7 选人（可多选，⇧A 全选）再按 A–H 记下他们的答案，0 不会，⌫ 清掉选中的人的答案；Tab 切换边看图；回车揭晓答案、按每人的答案发奖并记录；Esc 只揭晓不发奖。"
                 : usePerStudent
                 ? "键盘：直接点对/错，或按 1–7 选人（A 全选）再按 D（对）/ C（错），⌫ 清除；Tab 切换边看图；回车揭晓并发奖；Esc 只揭晓不发奖。"
                 : "键盘：1–7 选人（⇧A 全选），A–H 选答案，0 不会，⌫ 撤回；Tab 切换边看图；回车揭晓答案、同时发奖并记录；Esc 只揭晓不发奖。").font(.caption).foregroundStyle(GameTheme.muted)
    }
    private var marks: [String: String] {
        var m: [String: String] = [:]
        for s in model.sent { if let id = game.campaign?.engine.state.players.first(where: { $0.shortName == s.name })?.id { m[id] = s.right ? "✓" : "✗" } }
        return m
    }
}

/// The students nobody picked on the last shared question: put it in their mistakes, or not (no dialog, so the
/// next question can be picked meanwhile).
struct SkippedPromptBar: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    var body: some View {
        if let p = game.skippedPrompt {
            VStack(alignment: .leading, spacing: 6) {
                Text("没选到：\(p.names)").font(.callout.bold()).foregroundStyle(GameTheme.ink).lineLimit(2)
                HStack(spacing: 8) {
                    Text(p.pendingMiniGame.map { "上一题记到他们的错题里吗？（选完后统计正确率结算\($0.kindTitle)）" } ?? "上一题记到他们的错题里吗？")
                        .font(.caption).foregroundStyle(GameTheme.muted)
                    Spacer()
                    Button("不记") { game.answerSkippedPrompt(record: false) }.buttonStyle(GlassIconButtonStyle())
                    Button("记入错题") { game.answerSkippedPrompt(record: true) }.buttonStyle(GlassIconButtonStyle(prominent: true))
                }
            }
            .padding(10).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.orange.opacity(0.4), lineWidth: 1))
        }
    }
}

/// ⇧Q with 老师点选 (or 重新选题): choose the class question from the list; with a random way, draw one.
struct ClassQuizPickPanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var settings = QuizDrawSettings.shared
    var onPick: (Int) -> Void
    var onDraw: () -> Void
    var onClose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person.3.fill").font(.title2).foregroundStyle(GameTheme.primary)
                Text("全班题 · 选题").font(.title3.bold())
                Text("课程：\(QuizLibrary.shared.active ?? "未选")").font(.caption).foregroundStyle(GameTheme.muted)
                Spacer()
                Button { onClose() } label: { Label("关闭 (Esc)", systemImage: "xmark") }.buttonStyle(GlassIconButtonStyle())
            }
            SkippedPromptBar(game: game)
            QuizDrawBar(game: game)
            if settings.mode == .manual {
                QuizPicker(game: game, onPick: onPick)
            } else {
                HStack {
                    Text(QuizDrawBar.source(settings) + "抽一题（全班没出过的优先）").font(.headline)
                    Spacer()
                    Button { onDraw() } label: { Label("抽一题 (⏎)", systemImage: "shuffle") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                }
                Spacer()
            }
        }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
    }
}

// MARK: - Flash-card practice (fixed entry, endless)

/// A flash card being corrected: both sides, its difficulty, and the dictionary's meanings of its English side
/// (tap one to use it).
@MainActor final class FlashCardDraft: ObservableObject {
    let index: Int
    @Published var front: String
    @Published var back: String
    @Published var difficulty: Int
    @Published var note: String?
    /// Which side is English (the word); the meanings fill the other side.
    let englishFront: Bool
    let senses: [ClassroomDictionary.Sense]
    init(index: Int, question q: QuizQuestion) {
        self.index = index
        let part = q.parts.first, backText = part.map { $0.options[$0.answer] } ?? ""
        let english = q.prompt.range(of: "[A-Za-z]", options: .regularExpression) != nil
        front = q.prompt; back = backText
        difficulty = min(3, max(1, q.difficulty ?? 1))
        englishFront = english
        senses = NotesDictionary.shared.ready()?.entry(english ? q.prompt : backText)?.senses ?? []
    }
    func use(_ meaning: String) { if englishFront { back = meaning } else { front = meaning } }
}

/// Correcting the card on screen (闪卡 → 编辑): its answers so far stay with it.
struct FlashCardEditor: View {
    @ObservedObject var draft: FlashCardDraft
    var onSave: () -> Void
    var onCancel: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("编辑闪卡", systemImage: "pencil").font(.headline)
                Spacer()
                Text("已有的作答记录会保留").font(.caption).foregroundStyle(GameTheme.muted)
            }
            HStack {
                Text("正面").font(.caption.bold()).foregroundStyle(GameTheme.muted).frame(width: 34, alignment: .leading)
                ClassroomTextField(placeholder: "正面", text: $draft.front, limit: 120).frame(height: 32)
                    .padding(.horizontal, 8).background(GlassFill.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            HStack {
                Text("背面").font(.caption.bold()).foregroundStyle(GameTheme.muted).frame(width: 34, alignment: .leading)
                ClassroomTextField(placeholder: "背面", text: $draft.back, limit: 200).frame(height: 32)
                    .padding(.horizontal, 8).background(GlassFill.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            HStack(spacing: 6) {
                Text("难度").font(.caption.bold()).foregroundStyle(GameTheme.muted).frame(width: 34, alignment: .leading)
                ForEach(1...3, id: \.self) { d in
                    let on = draft.difficulty == d
                    Button { draft.difficulty = d } label: {
                        Text(String(repeating: "★", count: d)).font(.callout.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                            .foregroundStyle(on ? Color.white : GameTheme.ink)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? GameTheme.primary : Color.white.opacity(0.55)))
                    }.buttonStyle(.plain)
                }
            }
            if !draft.senses.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(draft.senses.enumerated()), id: \.offset) { _, sense in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(sense.pos ?? "").font(.caption.bold()).foregroundStyle(GameTheme.muted).frame(width: 34, alignment: .leading)
                                FlowRow(spacing: 5) {
                                    ForEach(sense.meanings, id: \.self) { m in
                                        let on = (draft.englishFront ? draft.back : draft.front) == m
                                        Button { KeyHostingController<EmptyView>.endEditing(); draft.use(m) } label: {
                                            Text(m).font(.callout).padding(.horizontal, 8).padding(.vertical, 3)
                                                .foregroundStyle(on ? Color.white : GameTheme.ink)
                                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? GameTheme.primary : Color.white.opacity(0.55)))
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }.frame(maxHeight: 130)
            }
            if let note = draft.note { Text(note).font(.caption.bold()).foregroundStyle(.red) }
            HStack {
                Button { onCancel() } label: { Label("取消", systemImage: "xmark") }.buttonStyle(GlassIconButtonStyle())
                Spacer()
                Button { onSave() } label: { Label("保存", systemImage: "checkmark") }.buttonStyle(GlassIconButtonStyle(prominent: true))
            }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.5)))
    }
}

@MainActor final class PracticeModel: ObservableObject {
    @Published var player: String
    @Published var right = 0
    @Published var total = 0
    @Published var waiting = false
    /// The whole class answers the same card; the teacher picks who answered, then D / C.
    @Published var classwide = false
    @Published var players = Set<String>()
    /// Tap/input order of individually picked students in `players`.
    @Published var playerOrder: [String] = []
    /// Students picked via 全选 (always 共答, never 首答).
    @Published var bulkPlayerIDs = Set<String>()
    @Published var note: String?
    func togglePlayer(_ id: String) {
        if players.contains(id) {
            players.remove(id); playerOrder.removeAll { $0 == id }; bulkPlayerIDs.remove(id)
        } else {
            players.insert(id); playerOrder.removeAll { $0 == id }; playerOrder.append(id); bulkPlayerIDs.remove(id)
        }
        note = nil
    }
    func selectAll(_ everyone: Set<String>) {
        if players == everyone { players = []; playerOrder = []; bulkPlayerIDs = [] }
        else { players = everyone; playerOrder = []; bulkPlayerIDs = everyone }
        note = nil
    }
    func clearSelection() { players = []; playerOrder = []; bulkPlayerIDs = [] }
    var orderedSelectedPlayers: [String] { playerOrder.filter { players.contains($0) && !bulkPlayerIDs.contains($0) } }
    var selectedBadges: [String: QuizResponseKind] {
        let firstID = orderedSelectedPlayers.first
        var out: [String: QuizResponseKind] = [:]
        for id in players { out[id] = (id == firstID ? .first : .together) }
        return out
    }
    enum Order: String { case sequential, shuffled }
    /// In bank order or shuffled; remembered on this device.
    @Published var order: Order = Order(rawValue: UserDefaults.standard.string(forKey: "classroom.flashOrder") ?? "") ?? .sequential {
        didSet { UserDefaults.standard.set(order.rawValue, forKey: "classroom.flashOrder") }
    }
    /// The cards (bank indices) in the order they come, and where we are.
    @Published var deck: [Int] = []
    @Published var cursor = 0
    /// This round's marks per card (bank index → right), for the card list.
    @Published var results: [Int: Bool] = [:]
    @Published var showList = false
    /// The card being corrected (编辑).
    @Published var editing: FlashCardDraft?
    init(player: String, classwide: Bool = false) { self.player = player; self.classwide = classwide }
}

/// K from anywhere: flash cards for one student, one after another. D right / C wrong records it and moves on;
/// 1–7 switches student; Esc ends. Recorded for the report (错词), no reward. A switches to the whole class: one card
/// for everybody, 1–7 picks who answered (several at once), D / C records it for them, reveals and moves on.
struct PracticePanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var model: PracticeModel
    var onClose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("闪卡", systemImage: "rectangle.on.rectangle.angled").font(.title2.bold()).fixedSize()
                Picker("", selection: Binding(get: { model.classwide }, set: { game.setPracticeClasswide($0) })) {
                    Text("个人").tag(false); Text("全班").tag(true)
                }.pickerStyle(.segmented).frame(width: 170)
                Text("本轮 \(model.right)/\(model.total)").font(.callout.bold()).foregroundStyle(GameTheme.muted)
                Spacer()
                Button { onClose() } label: { Label("结束 (Esc)", systemImage: "xmark.circle") }.buttonStyle(GlassIconButtonStyle())
            }
            // Card first, then who answered: everything below the header scrolls on a short dock (iPad).
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let draft = model.editing {
                        FlashCardEditor(draft: draft, onSave: { game.saveFlashCardEdit() }, onCancel: { model.editing = nil })
                    } else if let live = game.quiz, live.mode == .practice {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("正面：\(live.question.prompt)").font(.title2.bold())
                                Spacer()
                                Button { game.editPracticeCard() } label: { Label("编辑 (E)", systemImage: "pencil") }.buttonStyle(GlassIconButtonStyle()).disabled(model.waiting)
                            }
                            let part = live.question.parts[0]
                            Text("背面：\(part.options[part.answer])").font(.title3.bold()).foregroundStyle(GameTheme.primary)
                            HStack(spacing: 12) {
                                Button { game.practiceAnswer(part.answer) } label: {
                                    Label("对 (D)", systemImage: "checkmark.circle.fill").font(.title3.bold()).frame(minWidth: 120).padding(.vertical, 10)
                                        .foregroundStyle(.green).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.green.opacity(0.12)))
                                }.buttonStyle(.plain).disabled(model.waiting)
                                Button { game.practiceAnswer(nil) } label: {
                                    Label("错 (C)", systemImage: "xmark.circle.fill").font(.title3.bold()).frame(minWidth: 120).padding(.vertical, 10)
                                        .foregroundStyle(.red).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.red.opacity(0.12)))
                                }.buttonStyle(.plain).disabled(model.waiting)
                            }
                        }
                    } else {
                        Label(model.classwide ? "当前课程没有闪卡。" : "题库里没有这位同学能练的闪卡。", systemImage: "tray").foregroundStyle(GameTheme.muted)
                    }
                    SkippedPromptBar(game: game)
                    if model.classwide {
                        HStack {
                            Text("谁回答了（1–7，可多选）").font(.headline)
                            Spacer()
                            Button { game.selectAllPracticePlayers() } label: { Label("全选 (A)", systemImage: "person.3.sequence.fill") }.buttonStyle(GlassIconButtonStyle())
                        }
                        QuizPlayerChips(game: game, selected: model.players, badges: model.selectedBadges) { id in game.togglePracticePlayer(id) }
                    } else {
                        QuizPlayerChips(game: game, selected: [model.player]) { id in game.switchPractice(to: id) }
                    }
                    if let note = model.note { Text(note).font(.caption.bold()).foregroundStyle(.orange) }
                    HStack(spacing: 10) {
                        Picker("", selection: Binding(get: { model.order }, set: { game.setPracticeOrder($0) })) {
                            Text("顺序").tag(PracticeModel.Order.sequential); Text("乱序").tag(PracticeModel.Order.shuffled)
                        }.pickerStyle(.segmented).frame(width: 130)
                        Button { game.stepPractice(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(GlassIconButtonStyle()).disabled(model.deck.isEmpty)
                        Text(model.deck.isEmpty ? "0/0" : "第 \(model.cursor + 1)/\(model.deck.count) 张").font(.callout.bold()).monospacedDigit()
                        Button { game.stepPractice(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(GlassIconButtonStyle()).disabled(model.deck.isEmpty)
                        Spacer()
                        Button { model.showList.toggle() } label: { Label(model.showList ? "收起列表" : "选卡", systemImage: "list.bullet.rectangle") }.buttonStyle(GlassIconButtonStyle(prominent: model.showList))
                    }
                    if model.showList, let c = game.campaign {
                        // Every card of the deck: tap one to show it now (✓ / ✗ = marked this round).
                        ScrollView {
                            FlowRow(spacing: 6) {
                                ForEach(Array(model.deck.enumerated()), id: \.offset) { pos, index in
                                    let current = pos == model.cursor, mark = model.results[index]
                                    Button { game.pickPracticeCard(pos) } label: {
                                        HStack(spacing: 4) {
                                            Text("\(pos + 1)").font(.caption2.bold()).foregroundStyle(current ? Color.white.opacity(0.8) : GameTheme.muted)
                                            Text(c.quizBank.indices.contains(index) ? c.quizBank[index].prompt : "?").font(.callout.weight(.semibold)).lineLimit(1)
                                            if let mark { Image(systemName: mark ? "checkmark" : "xmark").font(.caption.bold()).foregroundStyle(current ? .white : (mark ? Color.green : Color.red)) }
                                        }.padding(.horizontal, 9).padding(.vertical, 5)
                                        .foregroundStyle(current ? Color.white : GameTheme.ink)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(current ? GameTheme.primary : Color.white.opacity(0.55)))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.frame(maxHeight: 200)
                    }
                    Text(model.classwide
                         ? "键盘：1–7 选回答的同学，D 对、C 错：记录、揭晓背面并自动下一张；Tab 切换边看图；空格跳过这张；←/→ 上一张/下一张，O 顺序/乱序，A 全选（再按取消），Esc 结束。答对按难度发奖（★ 10 金币 / ★★ 20 / ★★★ 30，+1 行动，+1/2/3 积分），错词进报告。"
                         : "键盘：D 对、C 错，记录后自动下一张；Tab 切换边看图；←/→ 上一张/下一张，O 顺序/乱序；1–7 换人，A 切到全班并全选，Esc 结束。答对按难度发奖，错词进报告。").font(.caption).foregroundStyle(GameTheme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
    }
}

/// The teacher's question bank, kept by the app and split into courses (one per imported file, named after it).
/// The teacher picks the current course by hand; the open trip deals only from it. Trips (a fresh map every
/// lesson) only keep the questions they used and the answers, for rewards and the report.
@MainActor final class QuizLibrary: ObservableObject {
    static let shared = QuizLibrary()
    @Published private(set) var questions: [QuizQuestion] = []
    @Published private(set) var active: String? = UserDefaults.standard.string(forKey: "classroom.quizCourse") {
        didSet { UserDefaults.standard.set(active, forKey: "classroom.quizCourse") }
    }
    static let unsorted = "未分类"
    private var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ClassroomMeadow/quiz-bank.json")
    }
    private init() {
        if let data = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([QuizQuestion].self, from: data) {
            // Questions imported before courses existed go to "未分类".
            questions = list.map { q in var q = q; if q.course == nil { q.course = Self.unsorted }; return q }
        }
        if let active, !courses.contains(active) { self.active = courses.first }
        if active == nil { active = courses.first }
    }
    private func save() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(questions).write(to: url, options: .atomic)
    }
    /// Course names in the order they were first imported.
    var courses: [String] {
        var seen = Set<String>(); return questions.compactMap { q in q.course.flatMap { seen.insert($0).inserted ? $0 : nil } }
    }
    func questions(of course: String) -> [QuizQuestion] { questions.filter { $0.course == course } }
    var activeQuestions: [QuizQuestion] { active.map(questions(of:)) ?? [] }
    /// Adds a course (a file with the same name replaces that course) and makes it the current one.
    func add(course: String, _ list: [QuizQuestion]) {
        let tagged = list.map { q in var q = q; q.course = course; return q }
        questions.removeAll { $0.course == course }
        questions += tagged; save(); active = course
    }
    func select(_ course: String?) { active = course }
    /// Adds one card to a course in place (a flash card with the same front there is replaced); the course becomes
    /// current only when none is.
    /// The flash card with this front in the course, if there is one (fronts match without case).
    func card(front: String, in course: String) -> QuizQuestion? {
        questions.first { $0.course == course && $0.type == .flashcard && $0.prompt.lowercased() == front.lowercased() }
    }
    /// A corrected question takes the old one's place in its course (added when it is not there any more).
    func replace(_ old: QuizQuestion, with new: QuizQuestion) {
        if let i = questions.firstIndex(of: old) { questions[i] = new; save() }
        else { addCard(new, to: new.course ?? active ?? Self.lessonWords) }
    }
    func addCard(_ card: QuizQuestion, to course: String) {
        var card = card; card.course = course
        if let i = questions.firstIndex(where: { $0.course == course && $0.type == .flashcard && $0.prompt.lowercased() == card.prompt.lowercased() }) { questions[i] = card }
        else if let last = questions.lastIndex(where: { $0.course == course }) { questions.insert(card, at: last + 1) }
        else { questions.append(card) }
        save()
        if active == nil { active = course }
    }
    /// One question out of its course (answers already given stay in the trips).
    func remove(_ question: QuizQuestion) {
        if let i = questions.firstIndex(of: question) { questions.remove(at: i); save() }
    }
    func remove(course: String) {
        questions.removeAll { $0.course == course }; save()
        if active == course { active = courses.first }
    }
    func rename(_ course: String, to name: String) {
        let name = String(name.trimmingCharacters(in: .whitespaces).prefix(120))
        guard !name.isEmpty, name != course, !courses.contains(name) else { return }
        questions = questions.map { q in var q = q; if q.course == course { q.course = name }; return q }; save()
        if active == course { active = name }
    }
    static func sample() throws -> [QuizQuestion] {
        guard let url = Bundle.main.url(forResource: "quiz-sample", withExtension: "txt") else { throw GameError("示例题库缺失。") }
        return try QuizBankParser.parse(Data(contentsOf: url))
    }
    /// The course name for an imported file: its name without the extension.
    static func courseName(_ url: URL) -> String { String(url.deletingPathExtension().lastPathComponent.prefix(120)) }
}

/// Top bar course switch: the current course's name; the menu lists every course.
struct QuizCourseMenu: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var library = QuizLibrary.shared
    var body: some View {
        Menu {
            ForEach(library.courses, id: \.self) { c in
                Button { game.selectQuizCourse(c) } label: {
                    Label("\(c)（\(library.questions(of: c).count) 题）", systemImage: library.active == c ? "checkmark" : "book.closed")
                }
            }
            Divider()
            Button { game.openBankEditor() } label: { Label("编辑题目…", systemImage: "square.and.pencil") }
            Button { game.openQuizBank() } label: { Label("题库管理…", systemImage: "text.book.closed") }
        } label: {
            Label(library.active ?? "题库", systemImage: "text.book.closed").lineLimit(1)
        } primaryAction: { game.openQuizBank() }
    }
}

/// "题库": the courses (import a file = a course named after it), which one is current, rename / delete.
struct QuizBankPanel: View {
    @ObservedObject var game: MeadowTeacherCoordinator
    @ObservedObject var library = QuizLibrary.shared
    var onClose: () -> Void
    @State private var importing = false
    @State private var note: String?
    @State private var renaming: String?
    @State private var newName = ""
    @State private var deleting: String?

    private func summary(_ list: [QuizQuestion]) -> String {
        let kinds = QuizKind.allCases.compactMap { k -> String? in let n = list.filter { $0.type == k }.count; return n > 0 ? "\(k.title) \(n)" : nil }
        let levels = (1...3).compactMap { d -> String? in let n = list.filter { ($0.difficulty ?? 1) == d }.count; return n > 0 ? String(repeating: "★", count: d) + " \(n)" : nil }
        return (kinds + levels).joined(separator: " · ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("题库", systemImage: "text.book.closed.fill").font(.title2.bold())
                    Text(library.active.map { "当前课程：\($0)" } ?? "还没有当前课程").font(.callout).foregroundStyle(GameTheme.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { importing = true } label: { Label("导入课程", systemImage: "square.and.arrow.down") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                Button { game.openQuizPrompts() } label: { Label("出题提示词", systemImage: "wand.and.stars") }.buttonStyle(GlassIconButtonStyle())
                Menu {
                    Button { loadSample() } label: { Label("载入示例题库", systemImage: "text.book.closed") }
                    Divider()
                    Text("文件格式见 docs/question-bank-format.md")
                } label: { Label("更多", systemImage: "ellipsis.circle") }.buttonStyle(GlassIconButtonStyle()).menuStyle(.button)
                Button { onClose() } label: { Label("完成", systemImage: "checkmark") }.buttonStyle(GlassIconButtonStyle())
            }
            Text("点一门课设为当前课程，答题和闪卡都从它出题。导入的文件名就是课程名，同名再导入会更新。").font(.caption).foregroundStyle(GameTheme.muted)
            if let note { Text(note).font(.callout.bold()).foregroundStyle(note.hasPrefix("✓") ? GameTheme.primary : .red) }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 8) {
                        if library.courses.isEmpty {
                            VStack(spacing: 12) {
                                Label("还没有课程", systemImage: "tray").font(.headline).foregroundStyle(GameTheme.muted)
                                HStack {
                                    Button { importing = true } label: { Label("导入课程", systemImage: "square.and.arrow.down") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                                    Button { loadSample() } label: { Label("载入示例题库", systemImage: "text.book.closed") }.buttonStyle(GlassIconButtonStyle())
                                }
                            }.frame(maxWidth: .infinity).padding(.vertical, 40)
                        }
                        ForEach(library.courses, id: \.self) { c in courseRow(c).id(c) }
                    }
                }
                .onAppear { if let a = library.active { proxy.scrollTo(a, anchor: .center) } }
            }
        }
        .confirmationDialog("删除课程“\(deleting ?? "")”？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { c in
            Button("删除这门课", role: .destructive) { library.remove(course: c); game.applyQuizCourse(); note = "✓ 已删除“\(c)”（已作答的记录保留在行程里）"; deleting = nil }
            Button("取消", role: .cancel) { deleting = nil }
        } message: { _ in Text("题目会从题库移除，已作答的记录仍保留在行程里。") }
        .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassBackdrop())
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .json, .text], allowsMultipleSelection: true) { result in
            do {
                var names: [String] = []
                for url in try result.get() {
                    let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let list = try QuizBankParser.parse(Data(contentsOf: url))
                    let name = QuizLibrary.courseName(url)
                    library.add(course: name, list); names.append("\(name)（\(list.count) 题）")
                }
                game.applyQuizCourse()
                note = "✓ 已导入：" + names.joined(separator: "、") + "，当前课程：\(library.active ?? "")"
            } catch { note = "导入失败：\(error.localizedDescription)" }
        }
    }
    @ViewBuilder private func courseRow(_ c: String) -> some View {
        let on = library.active == c, list = library.questions(of: c)
        HStack(spacing: 10) {
            Button { game.selectQuizCourse(c) } label: {
                HStack(spacing: 10) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? GameTheme.primary : GameTheme.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c).font(.headline).foregroundStyle(GameTheme.ink).lineLimit(1)
                        Text("\(list.count) 题 · " + summary(list)).font(.caption).foregroundStyle(GameTheme.muted).lineLimit(1)
                    }
                    Spacer()
                    if on { Text("当前课程").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(GameTheme.primary)) }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if renaming == c {
                ClassroomTextField(placeholder: c, text: $newName, limit: 60, onSubmit: { library.rename(c, to: newName); renaming = nil; game.applyQuizCourse() }).frame(width: 180, height: 30)
                    .padding(.horizontal, 8).background(GlassFill.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Button { library.rename(c, to: newName); renaming = nil; game.applyQuizCourse() } label: { Label("确定", systemImage: "checkmark") }.buttonStyle(GlassIconButtonStyle(prominent: true))
                Button { renaming = nil } label: { Label("取消", systemImage: "xmark") }.buttonStyle(GlassIconButtonStyle())
            } else {
                Button { game.openBankEditor(course: c, back: true) } label: { Label("编辑题目", systemImage: "square.and.pencil") }.buttonStyle(GlassIconButtonStyle())
                Menu {
                    Button { newName = c; renaming = c } label: { Label("改名", systemImage: "character.cursor.ibeam") }
                    Button(role: .destructive) { deleting = c } label: { Label("删除这门课…", systemImage: "trash") }
                } label: { Label("更多", systemImage: "ellipsis") }.buttonStyle(GlassIconButtonStyle()).menuStyle(.button)
            }
        }
        .padding(10).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(on ? 0.7 : 0.4)))
    }
    private func loadSample() {
        do { let list = try QuizLibrary.sample(); library.add(course: "示例题库", list); game.applyQuizCourse(); note = "✓ 已载入示例题库（\(list.count) 题），并设为当前课程" }
        catch { note = "载入失败：\(error.localizedDescription)" }
    }
}
