//
//  BookPickerViewController.swift
//  MoSSyDesk
//
//  대시보드에서 "목록에서 선택"으로 띄우는 책 선택 화면.
//  고르면 제목을 콜백으로 돌려준다 — 실제 활성화는 여전히 책상 숨 인증을
//  통과해야만 일어난다(여기선 입력칸을 채워줄 뿐).
//

import UIKit

final class BookPickerViewController: UIViewController {

    private let store = BookStore.shared
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var books: [Book] = []

    /// 선택된 제목을 호출자에게 전달.
    var onPick: ((String) -> Void)?

    /// nil = 전체, true = 책만, false = 할 일만. (호출자가 present 전에 지정)
    var isReadingFilter: Bool?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = isReadingFilter == false ? "할 일 선택" : "책 선택"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(close))

        books = store.allBooks().filter { b in
            b.listed && (isReadingFilter.map { $0 == b.isReading } ?? true)
        }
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

    @objc private func close() { dismiss(animated: true) }
}

extension BookPickerViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int {
        books.isEmpty ? 1 : books.count
    }
    func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? {
        (isReadingFilter == false ? "저장된 할 일" : "저장된 책")
            + " (선택 후 책상에서 숨 인증 필요)"
    }
    func tableView(_ t: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = t.dequeueReusableCell(withIdentifier: "cell", for: ip)
        var cfg = cell.defaultContentConfiguration()
        if books.isEmpty {
            cfg.text = isReadingFilter == false ? "저장된 할 일 없음" : "저장된 책 없음"
            cfg.textProperties.color = .secondaryLabel
            cell.selectionStyle = .none
        } else {
            cfg.text = books[ip.row].title
            cell.selectionStyle = .default
        }
        cell.contentConfiguration = cfg
        return cell
    }
    func tableView(_ t: UITableView, didSelectRowAt ip: IndexPath) {
        guard !books.isEmpty else { return }
        let title = books[ip.row].title
        dismiss(animated: true) { [weak self] in self?.onPick?(title) }
    }
}
