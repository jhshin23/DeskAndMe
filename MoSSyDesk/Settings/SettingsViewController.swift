//
//  SettingsViewController.swift
//  MoSSyDesk
//
//  로그인/역할 모드 없음. 단일 공유 화면이라 여기엔 연결 설정만 둔다.
//
//  - 브로커(라즈베리파이) IP 입력 + 실제/Mock 전환
//  - Mock 사용 시: "유저 무응답 시뮬레이션" 스위치
//    → 뷰어가 숨 인증을 요청해도 책상에 사람이 없으면(또는 딴짓) 실패하는 경로.
//      "원격은 위조 불가 / 뷰어가 유저 부재를 잡아냄"을 데모할 수 있다.
//
//  (TextField + delegate, UISwitch — 작년 수업 범위)
//

import UIKit

final class SettingsViewController: UIViewController {

    private let app = AppMQTT.shared

    private let hostField = UITextField()
    private let failSwitch = UISwitch()
    private let failRow = UIStackView()
    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "센서 연결"
        view.backgroundColor = .systemBackground

        hostField.placeholder = "192.168.0.x"
        hostField.borderStyle = .roundedRect
        hostField.keyboardType = .decimalPad
        hostField.text = UserDefaults.standard.string(forKey: "brokerHost") ?? ""

        let connectReal = makeButton("실제 파이로 연결", #selector(tapConnectReal))
        let useMock = makeButton("Mock 으로 전환", #selector(tapUseMock))

        let failTitle = UILabel()
        failTitle.text = "유저 무응답 시뮬레이션 (Mock)"
        failTitle.font = .preferredFont(forTextStyle: .subheadline)
        failTitle.numberOfLines = 0
        failSwitch.isOn = app.mockSimulatesAuthFailure
        failSwitch.addTarget(self, action: #selector(failChanged), for: .valueChanged)
        failRow.axis = .horizontal
        failRow.spacing = 8
        failRow.addArrangedSubview(failTitle)
        failRow.addArrangedSubview(failSwitch)

        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [
            heading("브로커"),
            hostField, connectReal, useMock,
            divider(),
            failRow,
            divider(),
            statusLabel,
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        app.addObserver(self)
        updateStatus()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        app.removeObserver(self)
    }

    // MARK: - Builders

    private func makeButton(_ title: String, _ action: Selector) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.title = title
        let b = UIButton(configuration: cfg)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }
    private func heading(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.font = .preferredFont(forTextStyle: .headline); return l
    }
    private func caption(_ t: String) -> UILabel {
        let l = UILabel(); l.text = t; l.numberOfLines = 0
        l.font = .preferredFont(forTextStyle: .footnote); l.textColor = .secondaryLabel; return l
    }
    private func divider() -> UIView {
        let v = UIView(); v.backgroundColor = .separator
        v.heightAnchor.constraint(equalToConstant: 1).isActive = true; return v
    }

    private func updateStatus() {
        let kind = app.isUsingMock ? "Mock(가짜 센서)" : "실제 파이"
        let session = app.sessionState == .active ? "세션 진행 중" : "세션 없음"
        statusLabel.text = """
        현재 모드: \(kind)
        연결: \(app.isConnected ? "✅" : "❌")
        \(session)
        """
        failRow.isHidden = !app.isUsingMock
    }

    // MARK: - Actions

    @objc private func failChanged() {
        app.mockSimulatesAuthFailure = failSwitch.isOn
    }

    @objc private func tapConnectReal() {
        let host = hostField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !host.isEmpty else { return }
        UserDefaults.standard.set(host, forKey: "brokerHost")
        app.switchToReal(host: host)
        view.endEditing(true)
        updateStatus()
    }

    @objc private func tapUseMock() {
        app.switchToMock()
        failSwitch.isOn = app.mockSimulatesAuthFailure
        updateStatus()
    }
}

extension SettingsViewController: MQTTObserver {
    func appMQTT(didChangeConnection connected: Bool) { updateStatus() }
    func appMQTT(didChangeSession state: SessionState) { updateStatus() }
}
