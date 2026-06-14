//
//  BooksViewController.swift
//  MoSSyDesk
//
//  "내 책장" 탭. 인증을 통과해 등록된 책들의 목록 + 책별 요약.
//  탭하면 그 책의 독서 페이스 화면으로 들어간다.
//  (SNS 확장 시 이 책장이 공유/피드의 기본 단위가 된다)
//

import UIKit

final class BooksViewController: UIViewController {

    private let app = AppMQTT.shared
    private let store = BookStore.shared
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var books: [Book] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "책장"
        view.backgroundColor = .systemBackground

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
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
        books = store.allBooks().filter { $0.isReading && $0.listed }   // 책장엔 저장된 책만 (할 일·일회성 제외)
        tableView.reloadData()
    }
}

extension BooksViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int {
        books.isEmpty ? 1 : books.count
    }

    func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? {
        "책상에서 숨 인증으로 등록된 책 (책별 기록)"
    }

    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "cell", for: ip)
        var cfg = cell.defaultContentConfiguration()
        if books.isEmpty {
            cfg.text = "아직 등록된 책 없음"
            cfg.secondaryText = "대시보드에서 책 제목을 인증 등록하세요"
            cfg.textProperties.color = .secondaryLabel
            cell.accessoryType = .none
            cell.selectionStyle = .none
        } else {
            let b = books[ip.row]
            let active = (store.activeBook == b) ? (b.isReading ? "  ● 읽는 중" : "  ● 진행 중") : ""
            cfg.text = (b.isReading ? "" : "🗒 ") + b.title + active
            cfg.secondaryText = b.isReading
                ? "세션 \(b.sessionCount)회 · 넘김 \(b.flips.count)회\n독서 \(b.cumulativeText) · 순공 \(b.pureStudyText)"
                : "세션 \(b.sessionCount)회 · 독서 아님\n활동 \(b.cumulativeText) · 순공 \(b.pureStudyText)"
            cfg.secondaryTextProperties.numberOfLines = 0
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        }
        cell.contentConfiguration = cfg
        return cell
    }

    func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        t.deselectRow(at: ip, animated: true)
        guard !books.isEmpty else { return }
        navigationController?.pushViewController(
            BookPaceViewController(book: books[ip.row]), animated: true)
    }
}

extension BooksViewController: MQTTObserver {
    // 새 책 등록/넘김 시 목록 요약 갱신.
    func appMQTT(didReceiveAuthResult result: AuthResult) {
        if case .bookTitleAccepted = result { reload() }
    }
    func appMQTT(didReceivePageFlip flip: PageFlip) { reload() }
}
