//
//  HomeViewController.swift
//  MoSSyDesk
//
//  도입(첫) 화면. 책상 현황 + 마지막으로 읽었거나 읽는 중인 책을 보여주고,
//  유저 동작 / 뷰어 탭으로 바로 들어가는 진입 버튼을 둔다.
//  (로그인 없음 — 탭 전환 단축일 뿐, 막는 관문이 아니다)
//

import UIKit

final class HomeViewController: UIViewController {

    private let app = AppMQTT.shared
    private let store = BookStore.shared

    private let connectionLabel = UILabel()
    private let statusCard = UILabel()
    private let pendingLabel = UILabel()
    private let bookCard = UILabel()
    private let distanceChart = RollingLineChartView(title: "거리(cm)", color: .systemRed)
    private let lightChart = RollingLineChartView(title: "조도", color: .systemOrange)

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "시스템 상태"   // 탭 라벨(`홈`)과 분리 — 라이브 대시보드
        view.backgroundColor = .systemBackground
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        app.addObserver(self)
        refreshConnection(app.isConnected)
        refreshStatus()
        refreshBook()
        pendingLabel.isHidden = !app.isAuthPending
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        app.removeObserver(self)
    }

    private func setupUI() {
        connectionLabel.font = .preferredFont(forTextStyle: .footnote)

        statusCard.font = .preferredFont(forTextStyle: .title3)
        statusCard.numberOfLines = 0
        statusCard.textAlignment = .center

        pendingLabel.font = .preferredFont(forTextStyle: .subheadline)
        pendingLabel.textColor = .systemOrange
        pendingLabel.textAlignment = .center
        pendingLabel.numberOfLines = 0
        pendingLabel.text = "⏳ 책상에서 숨 인증 진행 중…"
        pendingLabel.isHidden = true

        bookCard.font = .preferredFont(forTextStyle: .body)
        bookCard.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [
            connectionLabel,
            card(title: "책상 현황", content: stackV([statusCard, pendingLabel])),
            card(title: "마지막으로 읽었거나 읽는 중인 책", content: bookCard),
            card(title: "거리 (초음파)", content: chartBox(distanceChart)),
            card(title: "조도 (책장 넘김)", content: chartBox(lightChart)),
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    // MARK: - 빌더

    private func caption(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.numberOfLines = 0
        l.font = .preferredFont(forTextStyle: .footnote); l.textColor = .secondaryLabel; return l
    }
    private func chartBox(_ chart: RollingLineChartView, height: CGFloat = 150) -> UIView {
        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: height).isActive = true
        return chart
    }
    private func stackV(_ views: [UIView]) -> UIStackView {
        let s = UIStackView(arrangedSubviews: views); s.axis = .vertical; s.spacing = 6; return s
    }
    private func card(title: String, content: UIView) -> UIView {
        let header = UILabel()
        header.text = title
        header.font = .preferredFont(forTextStyle: .caption1)
        header.textColor = .secondaryLabel
        let v = UIStackView(arrangedSubviews: [header, content])
        v.axis = .vertical
        v.spacing = 6
        v.isLayoutMarginsRelativeArrangement = true
        v.layoutMargins = .init(top: 12, left: 14, bottom: 12, right: 14)
        v.backgroundColor = .secondarySystemBackground
        v.layer.cornerRadius = 12
        return v
    }

    // MARK: - 상태 반영

    private func refreshConnection(_ connected: Bool) {
        connectionLabel.text = connected ? "● 브로커 연결됨" : "○ 연결 끊김"
        connectionLabel.textColor = connected ? .systemGreen : .systemRed
    }

    private func refreshStatus() {
        if app.sessionState == .active {
            let seat = app.seatState?.displayText ?? "착석 상태 확인 중…"
            statusCard.text = "세션 진행 중\n\(seat)"
        } else {
            statusCard.text = "세션 없음\n유저가 착석 인증으로 시작합니다"
        }
    }

    private func refreshBook() {
        guard let book = store.activeBook ?? store.allBooks().first else {
            bookCard.text = "아직 등록된 책이 없어요.\n유저 동작에서 책 제목을 인증 등록하세요."
            return
        }
        let state: String
        if book == store.activeBook && app.sessionState == .active {
            state = "📖 읽는 중"
        } else if book == store.activeBook {
            state = "📖 선택됨 (세션 시작 전)"
        } else {
            state = "📕 마지막으로 읽은 책"
        }
        bookCard.text = """
        \(state)
        \(book.title)
        세션 \(book.sessionCount)회 · 넘김 \(book.flips.count)회
        독서 \(book.cumulativeText) · 순공 \(book.pureStudyText)
        """
    }
}

// MARK: - MQTTObserver

extension HomeViewController: MQTTObserver {
    func appMQTT(didChangeConnection connected: Bool) { refreshConnection(connected) }
    func appMQTT(didReceiveDistance cm: Double) { distanceChart.append(cm) }
    func appMQTT(didReceiveLight value: Int) { lightChart.append(Double(value)) }
    func appMQTT(didChangeSeat state: SeatState) { refreshStatus() }
    func appMQTT(didChangeSession state: SessionState) { refreshStatus(); refreshBook() }
    func appMQTT(didChangeAuthPending pending: Bool) { pendingLabel.isHidden = !pending }
    func appMQTT(didReceivePageFlip flip: PageFlip) { refreshBook() }
    func appMQTT(didReceiveAuthResult result: AuthResult) { refreshBook() }
}
