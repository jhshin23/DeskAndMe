//
//  UserViewController.swift
//  MoSSyDesk
//
//  "유저" 탭 — 책상 주인이 자기 공부를 통제하는 동작만. 관찰(차트·착석)은
//  홈 탭에 있으므로 여기선 동작에 집중해 깔끔하게 둔다(탭 분리, 로그인 없음).
//
//   - 세션 시작/종료(착석/떠나기 인증), 책 제목 등록/목록 선택
//   - 성공 여부는 책상 앞 사람의 물리 숨인증으로만 성립한다.
//

import UIKit

final class UserViewController: UIViewController {

    private let app = AppMQTT.shared

    private let pendingLabel = UILabel()
    private let actionResultLabel = UILabel()
    private let activeBookLabel = UILabel()
    private let bookTitleField = UITextField()

    private var startBtn = UIButton()
    private var leaveBtn = UIButton()
    private var titleBtn = UIButton()
    private var pickBtn = UIButton()
    private var closeBtn = UIButton()
    private var isTaskMode = false                  // false = 독서, true = 다른 할 일
    private let readingBtn = UIButton(configuration: .filled())
    private let taskBtn    = UIButton(configuration: .tinted())
    private let savedSwitch = UISwitch()
    private let scroll = UIScrollView()              // 키보드 회피용으로 프로퍼티화

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "책상 인증"
        view.backgroundColor = .systemBackground
        setupUI()
        // 키보드 회피 — 키보드가 가린 만큼 스크롤 inset 늘림.
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(keyboardWillChange(_:)),
                       name: UIResponder.keyboardWillShowNotification, object: nil)
        nc.addObserver(self, selector: #selector(keyboardWillChange(_:)),
                       name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        nc.addObserver(self, selector: #selector(keyboardWillHide(_:)),
                       name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func keyboardWillChange(_ note: Notification) {
        guard let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
                            as? NSValue)?.cgRectValue else { return }
        let overlap = max(0, view.bounds.maxY - frame.minY)
        scroll.contentInset.bottom = overlap
        scroll.verticalScrollIndicatorInsets.bottom = overlap
        if bookTitleField.isFirstResponder {
            let r = scroll.convert(bookTitleField.bounds, from: bookTitleField)
            scroll.scrollRectToVisible(r.insetBy(dx: 0, dy: -16), animated: true)
        }
    }
    @objc private func keyboardWillHide(_ note: Notification) {
        scroll.contentInset.bottom = 0
        scroll.verticalScrollIndicatorInsets.bottom = 0
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        app.addObserver(self)
        applyPending(app.isAuthPending)
        refreshActiveBook()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        app.removeObserver(self)
    }

    private func setupUI() {

        pendingLabel.font = .preferredFont(forTextStyle: .subheadline)
        pendingLabel.textColor = .systemOrange
        pendingLabel.numberOfLines = 0
        pendingLabel.textAlignment = .center
        pendingLabel.text = "⏳ 책상에서 인증을 진행하세요… (대기 중)"
        pendingLabel.isHidden = true

        actionResultLabel.font = .preferredFont(forTextStyle: .subheadline)
        actionResultLabel.textColor = .secondaryLabel
        actionResultLabel.numberOfLines = 0
        actionResultLabel.text = "세션/책 제목 인증 결과가 표시됩니다"

        activeBookLabel.font = .preferredFont(forTextStyle: .footnote)
        activeBookLabel.textColor = .secondaryLabel
        activeBookLabel.numberOfLines = 0

        bookTitleField.placeholder = "책 제목 입력 (또는 목록에서 선택)"
        bookTitleField.borderStyle = .roundedRect
        bookTitleField.delegate = self
        bookTitleField.returnKeyType = .done
        // 키보드 위에 "완료" 툴바 — 입력 안 하고도 닫을 수 있게.
        let toolbar = UIToolbar()
        toolbar.sizeToFit()
        toolbar.items = [
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(dismissKeyboard))
        ]
        bookTitleField.inputAccessoryView = toolbar

        let sitGreen    = UIColor(red: 0.18, green: 0.55, blue: 0.20, alpha: 1)   // 진녹
        let leaveOrange = UIColor(red: 0.78, green: 0.35, blue: 0.08, alpha: 1)   // 진주황
        startBtn = makeButton("책상에 앉기", #selector(tapStart), tint: sitGreen)
        leaveBtn = makeButton("책상 떠나기", #selector(tapLeave), tint: leaveOrange)
        pickBtn  = makeButton("목록에서 선택", #selector(tapPick))
        titleBtn = makeButton("책 제목 등록 (인증)", #selector(tapInputTitle))
        closeBtn = makeButton("책 덮기 (인증)", #selector(tapClose))

        readingBtn.addTarget(self, action: #selector(pickReading), for: .touchUpInside)
        taskBtn.addTarget(self, action: #selector(pickTask), for: .touchUpInside)
        let kindStack = UIStackView(arrangedSubviews: [readingBtn, taskBtn])
        kindStack.axis = .vertical
        kindStack.distribution = .fillEqually
        kindStack.spacing = 6
        applyKindStyles()                  // 초기: 독서 선택

        let savedLabel = UILabel()
        savedLabel.text = "목록에 저장"
        savedLabel.font = .preferredFont(forTextStyle: .subheadline)
        savedSwitch.isOn = false           // 기본 일회성 — 켜면 책장·picker에 저장
        let savedRow = UIStackView(arrangedSubviews: [savedLabel, UIView(), savedSwitch])
        savedRow.axis = .horizontal
        savedRow.alignment = .center

        let togglesRow = UIStackView(arrangedSubviews: [kindStack, savedRow])
        togglesRow.axis = .horizontal
        togglesRow.distribution = .fillEqually
        togglesRow.spacing = 16
        togglesRow.alignment = .center     // 짧은 savedRow가 키 작은 kindStack 옆에서 가운데로

        let sessionRow = UIStackView(arrangedSubviews: [startBtn, leaveBtn])
        sessionRow.axis = .horizontal
        sessionRow.distribution = .fillEqually
        sessionRow.spacing = 10

        let stack = UIStackView(arrangedSubviews: [
            card(title: "인증 결과", content: actionResultLabel),
            pendingLabel,
            sectionTitle("공부 세션"),
            sessionRow,
            sectionTitle("읽을 책 / 다른 할 일"),
            activeBookLabel, togglesRow, bookTitleField, pickBtn, titleBtn, closeBtn,
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll)

        // 빈 곳 아무 데나 탭해도 키보드 닫힘 — 버튼 탭은 막지 않음.
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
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

    private func makeButton(_ title: String, _ action: Selector, tint: UIColor? = nil) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.title = title
        cfg.cornerStyle = .medium
        if let tint { cfg.baseBackgroundColor = tint }
        let b = UIButton(configuration: cfg)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }
    private func sectionTitle(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.font = .preferredFont(forTextStyle: .headline); return l
    }
    private func caption(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.numberOfLines = 0
        l.font = .preferredFont(forTextStyle: .footnote); l.textColor = .secondaryLabel; return l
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

    private func applyPending(_ pending: Bool) {
        pendingLabel.isHidden = !pending
        [startBtn, leaveBtn, titleBtn].forEach { $0.isEnabled = !pending }
        updateCloseButton()
    }

    /// 책 덮기/끝내기는 활성 항목이 있고 대기 중이 아닐 때만.
    private func updateCloseButton() {
        let active = BookStore.shared.activeBook
        closeBtn.isEnabled = !app.isAuthPending && active != nil
        // 활성 항목이 있으면 그 종류로, 없으면 스위치 의사로 — 전환 즉시 바뀜.
        let endish = active != nil ? (active?.isReading == false) : isTaskMode
        setButtonTitle(closeBtn, endish ? "끝내기 (인증)" : "책 덮기 (인증)")
    }

    private func setButtonTitle(_ b: UIButton, _ t: String) {
        var c = b.configuration
        c?.title = t
        b.configuration = c
    }

    private func refreshActiveBook() {
        updateCloseButton()
        guard let book = BookStore.shared.activeBook else {
            activeBookLabel.text = "📖 읽을 책: 없음 (제목 인증 등록 필요)"
            return
        }
        let icon = book.kindIcon, verb = book.kindVerb
        activeBookLabel.text = app.sessionState == .active
            ? "\(icon) \(book.title) — \(verb) 중 (기록 중)"
            : "\(icon) \(book.title) — 이름만 정함. 착석 세션을 시작하면 \(verb) 기록이 시작됩니다"
    }

    // MARK: - Actions

    @objc private func tapStart() { app.requestAuth(.startSitting) }
    @objc private func tapLeave() { app.requestAuth(.leave) }
    @objc private func tapInputTitle() {
        let t = bookTitleField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !t.isEmpty else { return }
        // 인증 보내기 직전, 종류(독서/활동)와 목록 저장 여부를 앱이 기억해 둔다.
        BookStore.shared.notePending(title: t,
                                     isReading: !isTaskMode,
                                     listed: savedSwitch.isOn)
        app.requestAuth(.inputBookTitle(t))
        view.endEditing(true)
    }

    @objc private func pickReading() {
        guard isTaskMode else { return }
        isTaskMode = false
        applyKindStyles()
        applyKindChange()
    }
    @objc private func pickTask() {
        guard !isTaskMode else { return }
        isTaskMode = true
        applyKindStyles()
        applyKindChange()
    }
    private func applyKindStyles() {
        readingBtn.configuration = kindCfg(title: "📖 독서",
                                           selected: !isTaskMode, tint: .systemBlue)
        taskBtn.configuration    = kindCfg(title: "🗒 다른 할 일",
                                           selected: isTaskMode, tint: .systemPurple)
    }
    private func kindCfg(title: String, selected: Bool, tint: UIColor) -> UIButton.Configuration {
        var cfg = selected ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        cfg.title = title
        cfg.cornerStyle = .medium
        cfg.baseBackgroundColor = tint
        return cfg
    }
    private func applyKindChange() {
        bookTitleField.placeholder = isTaskMode
            ? "할 일 이름 (또는 목록에서 선택)"
            : "책 제목 입력 (또는 목록에서 선택)"
        setButtonTitle(titleBtn, isTaskMode ? "할 일 등록 (인증)" : "책 제목 등록 (인증)")
        updateCloseButton()                // 전환 즉시 책 덮기↔끝내기 반영
    }
    @objc private func tapPick() {
        let picker = BookPickerViewController()
        picker.isReadingFilter = !isTaskMode           // 책 모드=책만, 할 일 모드=할 일만
        picker.onPick = { [weak self] title in self?.bookTitleField.text = title }
        present(UINavigationController(rootViewController: picker), animated: true)
    }
    @objc private func tapClose() { app.requestAuth(.closeBook) }
    @objc private func dismissKeyboard() { view.endEditing(true) }
}

extension UserViewController: MQTTObserver {
    func appMQTT(didChangeSession state: SessionState) { refreshActiveBook() }
    func appMQTT(didChangeAuthPending pending: Bool) { applyPending(pending) }
    func appMQTT(didReceiveAuthResult result: AuthResult) {
        switch result {
        case .breathSuccess, .breathFail:
            break   // 뷰어 탭에서 표시
        case .bookTitleAccepted:
            actionResultLabel.text = result.userText
            actionResultLabel.textColor = .label
            bookTitleField.text = ""
            refreshActiveBook()
        case .bookClosed:
            actionResultLabel.text = result.userText  // "책 덮기 완료"
            actionResultLabel.textColor = .label
            refreshActiveBook()                       // BookStore 가 이미 해제함
        default:
            actionResultLabel.text = result.userText
            actionResultLabel.textColor = .label
        }
    }
}

extension UserViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
