//
//  BookPaceViewController.swift
//  MoSSyDesk
//
//  한 권의 책에 대한 독서 페이스: 넘김 간격 막대그래프 + 사실 요약 + 기록 목록.
//  활성 책이면 새 넘김이 들어올 때 실시간으로 갱신된다.
//
//  ⚠️ "빠르다/느리다"는 책에 따라 다르므로 평가하지 않는다(사실만).
//

import UIKit

final class BookPaceViewController: UIViewController {

    private let app = AppMQTT.shared
    private let store = BookStore.shared
    private let book: Book

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let summaryLabel = UILabel()
    private let chartView = SpeedLineChartView()
    private var records: [FlipRecord] = []

    init(book: Book) {
        self.book = book
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = book.title
        view.backgroundColor = .systemBackground

        summaryLabel.numberOfLines = 0
        summaryLabel.font = .preferredFont(forTextStyle: .subheadline)
        summaryLabel.textColor = .secondaryLabel

        chartView.translatesAutoresizingMaskIntoConstraints = false
        chartView.heightAnchor.constraint(equalToConstant: 200).isActive = true

        let header = UIStackView(arrangedSubviews: [summaryLabel, chartView])
        header.axis = .vertical
        header.spacing = 10
        header.isLayoutMarginsRelativeArrangement = true
        header.layoutMargins = .init(top: 12, left: 20, bottom: 12, right: 20)
        header.translatesAutoresizingMaskIntoConstraints = false

        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(header)
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            tableView.topAnchor.constraint(equalTo: header.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        app.addObserver(self)
        reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        app.removeObserver(self)
    }

    private func reload() {
        records = book.orderedFlips

        // x축 = "누적 독서 시간"(= 책 펼친 구간 길이 합, '독서 시간'과 같은 축).
        // 구간을 순서대로 돌며 (이전 구간 길이 합 + 그 구간 안에서의 경과)로 위치를
        // 잡고 10분 버킷팅. y = 시간당 넘김(회/시간) = 그 10분 넘김 수 × 6.
        // 구간 기록이 없는 옛 데이터는 세션을 구간처럼 폴백.
        let bucketMin = 10.0
        let bucketSec = bucketMin * 60.0
        var speed: [(x: Double, y: Double)] = []
        let now = Date()
        let spans: [(start: Date, end: Date)] = book.orderedSegments.isEmpty
            ? book.orderedSessions.map { ($0.startedAt, $0.endedAt ?? now) }
            : book.orderedSegments.map { ($0.startedAt, $0.endedAt ?? now) }
        if !spans.isEmpty {
            let bucketCount = max(1, Int(ceil(book.cumulativeSeconds / bucketSec)))
            var counts = Array(repeating: 0, count: bucketCount)
            var base = 0.0   // 이전 구간들의 독서 시간 합(초)
            let allFlips = book.orderedFlips
            for span in spans {
                let dur = max(span.end.timeIntervalSince(span.start), 0)
                for f in allFlips where f.at >= span.start && f.at <= span.end {
                    let inSpan = min(max(f.at.timeIntervalSince(span.start), 0), dur)
                    let idx = min(bucketCount - 1, Int((base + inSpan) / bucketSec))
                    counts[max(0, idx)] += 1
                }
                base += dur
            }
            speed = counts.enumerated().map { (i, c) in
                (x: Double(i) * bucketMin, y: Double(c) * (60.0 / bucketMin))  // 회/시간
            }
        }
        chartView.update(speed: speed)
        chartView.isHidden = !book.isReading

        summaryLabel.text = book.isReading
            ? """
            x=독서 시간(분, 펼친·착석 구간 합) · y=시간당 넘김(회/시간, 10분 단위) — 평가 안 함.
            세션 \(book.sessionCount)회 · 총 \(records.count)회 넘김
            독서 시간 \(book.cumulativeText) · 순공 \(book.pureStudyText)
            """
            : """
            독서 아님 (다른 할 일) — 넘김·속도 기록 없음.
            세션 \(book.sessionCount)회
            활동 시간 \(book.cumulativeText) · 순공 \(book.pureStudyText)
            """
        tableView.reloadData()
    }

    private static func timeText(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "MM/dd HH:mm:ss"
        return f.string(from: d)
    }
}

extension BookPaceViewController: UITableViewDataSource {
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int {
        records.isEmpty ? 1 : records.count
    }
    func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? {
        book.isReading ? "넘김 기록 (최신순)" : "기록"
    }
    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "cell", for: ip)
        var cfg = cell.defaultContentConfiguration()
        if records.isEmpty {
            cfg.text = book.isReading ? "아직 넘김 없음" : "독서 아님 — 넘김 기록 없음"
            cfg.textProperties.color = .secondaryLabel
        } else {
            let r = records[records.count - 1 - ip.row]   // 최신순
            cfg.text = "\(r.flipCount)번째 넘김"
            cfg.secondaryText = r.gap >= 0
                ? "\(Self.timeText(r.at)) · 이전 +\(Int(r.gap))초"
                : "\(Self.timeText(r.at)) · 첫 넘김"
        }
        cell.contentConfiguration = cfg
        return cell
    }
}

extension BookPaceViewController: MQTTObserver {
    func appMQTT(didReceivePageFlip flip: PageFlip) {
        // BookStore 가 먼저 저장하므로, 이 책이 활성 책이면 다시 읽어 갱신.
        if store.activeBook == book { reload() }
    }
}
