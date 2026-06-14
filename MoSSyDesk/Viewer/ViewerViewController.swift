//
//  ViewerViewController.swift
//  MoSSyDesk
//
//  "뷰어" 탭 — 로그인 없이 화면(탭)으로만 분리한 뷰어 전용 면.
//   상단: 라이브 숨 인증 요청 + 유저 점검 결과 (뷰어↔유저 통로)
//   아래: "함께한 공부 다시보기" 피드 (study-with-me 본 느낌, 세션=에피소드)
//
//  숨 인증 요청은 세션 진행 중 + 부재중 아님일 때만 가능(착석 인증 전엔 불가).
//  성공 여부는 책상 앞 사람의 물리 숨인증으로만 — 원격(뷰어) 위조 불가.
//

import UIKit

final class ViewerViewController: UIViewController {

    private let app = AppMQTT.shared
    private let store = BookStore.shared
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    // 상단 라이브 컨트롤
    private let breathBtn = UIButton(configuration: .filled())
    private let breathHint = UILabel()
    private let livenessResultLabel = UILabel()

    private struct Episode {
        let dateText: String
        let durationText: String
        let focusText: String
        let flipCount: Int
        let spark: String
        let itemsText: String     // 세션 안의 책/활동, 오래 한 순
        let checkText: String
        let checkLog: String
    }
    private var episodes: [Episode] = []
    private var headerText = ""

    private var headerContainer: UIView!

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "책상 점검 — 다시보기"   // 탭 라벨엔 영향 안 주게 분리
        view.backgroundColor = .systemBackground

        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        tableView.tableHeaderView = makeHeader()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        app.addObserver(self)
        updateBreathAvailability()
        reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        app.removeObserver(self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // tableHeaderView 는 Auto Layout 자동 사이징이 안 되므로 직접 높이 계산.
        guard let header = tableView.tableHeaderView else { return }
        let target = CGSize(width: tableView.bounds.width,
                            height: UIView.layoutFittingCompressedSize.height)
        let h = header.systemLayoutSizeFitting(
            target, withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel).height
        if header.frame.height != h {
            header.frame.size.height = h
            tableView.tableHeaderView = header
        }
    }

    // MARK: - 상단 헤더(라이브 뷰어 컨트롤)

    private func makeHeader() -> UIView {

        let head = UILabel()
        head.text = "👀 유저 실재 점검"
        head.font = .preferredFont(forTextStyle: .headline)
        head.numberOfLines = 0

        let desc = caption("숨 인증을 요청하면 유저가 책상에서 숨으로 응답해야 성공합니다. "
                           + "무응답이면 실패 = 자리에 없거나 딴짓.")

        var cfg = breathBtn.configuration
        cfg?.title = "숨 인증 요청 (유저 점검)"
        cfg?.cornerStyle = .medium
        breathBtn.configuration = cfg
        breathBtn.addTarget(self, action: #selector(tapBreath), for: .touchUpInside)

        breathHint.font = .preferredFont(forTextStyle: .footnote)
        breathHint.textColor = .systemRed
        breathHint.numberOfLines = 0
        breathHint.isHidden = true

        let resultHeader = UILabel()
        resultHeader.text = "유저 점검 결과"
        resultHeader.font = .preferredFont(forTextStyle: .caption1)
        resultHeader.textColor = .secondaryLabel

        livenessResultLabel.font = .preferredFont(forTextStyle: .subheadline)
        livenessResultLabel.textColor = .secondaryLabel
        livenessResultLabel.numberOfLines = 0
        livenessResultLabel.text = "유저가 응답하면 결과가 표시됩니다"

        let box = UIStackView(arrangedSubviews: [
            head, desc, breathBtn, breathHint, resultHeader, livenessResultLabel,
        ])
        box.axis = .vertical
        box.spacing = 10
        box.isLayoutMarginsRelativeArrangement = true
        box.layoutMargins = .init(top: 16, left: 16, bottom: 16, right: 16)
        box.backgroundColor = .tertiarySystemBackground
        box.layer.cornerRadius = 14
        box.layer.borderWidth = 1
        box.layer.borderColor = UIColor.separator.cgColor
        box.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.addSubview(box)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            box.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            box.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            box.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8),
        ])
        headerContainer = container
        return container
    }

    private func caption(_ text: String) -> UILabel {
        let l = UILabel()
        l.text = text
        l.numberOfLines = 0
        l.font = .preferredFont(forTextStyle: .footnote)
        l.textColor = .secondaryLabel
        return l
    }

    private func updateBreathAvailability() {
        let can = app.canRequestBreath
        breathBtn.isEnabled = !app.isAuthPending && can
        breathHint.isHidden = can
        if !can {
            breathHint.text = app.sessionState != .active
                ? "🚫 유저가 착석 인증으로 세션을 시작해야 숨 인증을 요청할 수 있어요."
                : "🚫 부재중으로 확인됨 — 자리에 돌아오면 숨 인증을 요청할 수 있어요."
        }
        view.setNeedsLayout()
    }

    @objc private func tapBreath() { app.requestAuth(.checkBreath) }

    // MARK: - 다시보기 집계

    private func reload() {
        let sessions = store.allSessions()
        let total = sessions.reduce(0.0) { $0 + $1.duration }
        let totalFocus = sessions.reduce(0.0) { $0 + $1.focusSeconds }
        headerText = sessions.isEmpty
            ? "아직 함께한 공부가 없어요. 유저가 착석 인증으로 세션을 시작하면 여기에 다시보기가 쌓여요."
            : "총 \(sessions.count)편 · 함께한 시간 \(Book.durationText(total)) · 순공 \(Book.durationText(totalFocus))"

        episodes = sessions.reversed().map { s in
            Episode(
                dateText: Self.dateText(s.startedAt),
                durationText: Book.durationText(s.duration),
                focusText: Book.durationText(s.focusSeconds),
                flipCount: s.flips.count,
                spark: Self.sparkline(for: s),
                itemsText: Self.itemsText(for: s),
                checkText: {
                    let ok = s.checkSuccessCount, no = s.checkFailCount
                    return (ok + no == 0) ? "숨 점검 없음" : "숨 점검 ✓\(ok) ✗\(no)"
                }(),
                checkLog: Self.checkLog(for: s))
        }
        tableView.reloadData()
    }

    private static func sparkline(for s: ReadingSession) -> String {
        let flips = s.flips.sorted { $0.at < $1.at }
        guard !flips.isEmpty else { return "활동 없음" }
        let duration = max(s.duration, 1)
        let cols = min(24, max(1, Int(ceil(duration / 300))))
        let slot = duration / Double(cols)
        var counts = Array(repeating: 0, count: cols)
        for f in flips {
            let i = min(cols - 1, Int(f.at.timeIntervalSince(s.startedAt) / slot))
            counts[max(0, i)] += 1
        }
        let blocks = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]
        let peak = counts.max() ?? 0
        return counts.map { c -> String in
            if c == 0 { return "·" }
            if peak <= 1 { return blocks[2] }
            let lvl = Int(round(Double(c) / Double(peak) * Double(blocks.count - 1)))
            return blocks[min(blocks.count - 1, max(0, lvl))]
        }.joined()
    }

    /// 세션 안의 책/활동을 "오래 한 순"으로. 단, 책은 한 덩어리로 뭉치고
    /// (그림이 책을 한 덩어리로 보여주므로) 읽은 책 제목을 함께 적는다.
    /// 할 일은 각각 따로 비교. 없으면 공부만.
    private static func itemsText(for s: ReadingSession) -> String {
        var totals: [Book: Double] = [:]
        if s.segments.isEmpty {
            if let b = s.book { totals[b] = s.duration }
        } else {
            for seg in s.segments where seg.book != nil {
                totals[seg.book!, default: 0] += seg.duration
            }
        }
        guard !totals.isEmpty else { return "· 책상 이용" }

        let readingPairs = totals.filter { $0.key.isReading }
            .sorted { $0.value > $1.value }                 // 오래 읽은 책 먼저
        let readingSecs = readingPairs.reduce(0) { $0 + $1.value }

        var entries: [(text: String, secs: Double)] = []
        if readingSecs > 0 {
            let titles = readingPairs.map { $0.key.title }.joined(separator: ", ")
            entries.append(("📖 독서 · \(Book.durationText(readingSecs)) — \(titles)",
                            readingSecs))
        }
        for (book, secs) in totals where !book.isReading {
            entries.append(("🗒 \(book.title) · \(Book.durationText(secs))", secs))
        }
        return entries.sorted { $0.secs > $1.secs }
            .map { $0.text }
            .joined(separator: "\n")
    }

    private static func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d (E) HH:mm"
        f.locale = Locale(identifier: "ko_KR")
        return f.string(from: d)
    }

    private static func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    /// "점검: 14:05✓ 14:32✗ …" — 최근 8건만, 더 있으면 앞에 …
    private static func checkLog(for s: ReadingSession) -> String {
        let all = s.orderedChecks
        guard !all.isEmpty else { return "" }
        let shown = all.suffix(8)
        let body = shown.map { "\(hm($0.at))\($0.success ? "✓" : "✗")" }.joined(separator: " ")
        return "점검: \(all.count > 8 ? "… " : "")\(body)"
    }
}

extension ViewerViewController: UITableViewDataSource {
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int {
        episodes.isEmpty ? 1 : episodes.count
    }
    func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? {
        headerText
    }
    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "cell", for: ip)
        var cfg = cell.defaultContentConfiguration()
        if episodes.isEmpty {
            cfg.text = "다시보기 없음"
            cfg.textProperties.color = .secondaryLabel
            cell.selectionStyle = .none
        } else {
            let e = episodes[ip.row]
            cfg.text = "🪑 \(e.dateText)"
            var lines = [e.itemsText]                              // 책/활동 (제목)
            if e.flipCount > 0 {                                   // 그 바로 아래 넘김+그림
                lines.append("\(e.spark)  넘김 \(e.flipCount)회")
            }
            lines.append("⏱ \(e.durationText) · 순공 \(e.focusText)")
            lines.append(e.checkText)
            lines.append(e.checkLog)
            cfg.secondaryText = lines.filter { !$0.isEmpty }.joined(separator: "\n")
            cfg.secondaryTextProperties.numberOfLines = 0
            cfg.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            cell.selectionStyle = .none
        }
        cell.contentConfiguration = cfg
        return cell
    }
}

extension ViewerViewController: MQTTObserver {
    func appMQTT(didChangeSeat state: SeatState) { updateBreathAvailability() }
    func appMQTT(didChangeSession state: SessionState) {
        updateBreathAvailability()
        reload()
    }
    func appMQTT(didChangeAuthPending pending: Bool) { updateBreathAvailability() }
    func appMQTT(didReceivePageFlip flip: PageFlip) { reload() }
    func appMQTT(didReceiveAuthResult result: AuthResult) {
        switch result {
        case .breathSuccess, .breathFail:
            livenessResultLabel.text = "\(result.userText) · \(Self.hm(Date()))"
            livenessResultLabel.textColor = .label
            view.setNeedsLayout()
        default:
            break
        }
        reload()   // 숨 점검 기록(LivenessCheck)·세션 변화 반영
    }
}
