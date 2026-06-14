//
//  MockMQTTClient.swift
//  MoSSyDesk
//
//  하드웨어가 없을 때 작년 mqtt-fin.py 를 흉내 내는 가짜 트랜스포트.
//
//  ★ 정정된 설계 반영:
//   - seat/state(착석중/부재중)는 "세션이 열린 동안에만" 발행한다.
//     (착석 인증 성공 → 세션 열림, 떠나기 인증 성공 → 세션 닫힘)
//   - 인증은 책상에서의 물리 숨인증을 흉내 낸다. simulateAuthFailure 로
//     "사람이 없어서/뷰어가 위조 시도해서 실패"하는 경로도 시연할 수 있다.
//   - 거리/조도(ultrasonic/light)는 원작처럼 세션과 무관하게 계속 발행.
//

import Foundation

final class MockMQTTClient: MQTTClient {

    weak var delegate: MQTTClientDelegate?
    private(set) var isConnected = false
    var brokerHost = "mock"
    var brokerPort: UInt16 = 0

    /// 데모용: true 면 모든 인증이 실패한다("책상에 사람 없음 / 원격 위조 시도").
    var simulateAuthFailure = false

    private var timers: [Timer] = []
    private var sessionActive = false
    private var seated = true          // 세션 중 잠깐 자리 비움 시뮬레이션용
    private var flipCount = 0

    func connect() {
        guard !isConnected else { return }
        isConnected = true
        notify { $0.mqtt(self, didChangeConnection: true) }
        startAlwaysOnStreams()
    }

    func disconnect() {
        timers.forEach { $0.invalidate() }
        timers.removeAll()
        isConnected = false
        sessionActive = false
        notify { $0.mqtt(self, didChangeConnection: false) }
    }

    func requestAuth(_ request: AuthRequest) {
        // 책상에서 숨인증이 도는 척 1.2초 지연 후 결과.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.isConnected else { return }
            let ok = !self.simulateAuthFailure
            let result: AuthResult

            switch request {
            case .startSitting:
                if ok {
                    self.sessionActive = true
                    self.seated = true
                    result = .sittingAuthed
                    // 세션 열림 → 현재 착석 상태를 즉시 한 번 발행(retained 처럼).
                    self.notify { $0.mqtt(self, didChangeSeat: .seated) }
                } else {
                    result = .sittingNotAuthed
                }
            case .leave:
                if ok {
                    self.sessionActive = false
                    result = .awayAuthed
                } else {
                    result = .awayNotAuthed
                }
            case .inputBookTitle(let title):
                result = ok ? .bookTitleAccepted(title) : .bookTitleRejected
            case .closeBook:
                result = ok ? .bookClosed : .bookCloseNotAuthed
            case .checkBreath:
                // 세션 중 + 착석 중일 때만 사람이 숨으로 응답 가능.
                let present = self.sessionActive && self.seated
                result = (ok && present) ? .breathSuccess : .breathFail
            }
            self.notify { $0.mqtt(self, didReceiveAuthResult: result) }
        }
    }

    // MARK: - 항상 도는 스트림(거리/조도) + 세션 전용(착석/페이지)

    private func startAlwaysOnStreams() {
        // 거리: 0.5초 (원작 ultrasonic_loop). 세션 중이면 가까이, 아니면 멀리.
        schedule(every: 0.5) { [weak self] in
            guard let self else { return }
            let near = self.sessionActive && self.seated
            let base: Double = near ? 35 : 120
            self.notify { $0.mqtt(self, didReceiveDistance: base + .random(in: -8...8)) }
        }

        // 조도: 0.2초 (원작 light_shadow_loop)
        schedule(every: 0.2) { [weak self] in
            guard let self else { return }
            self.notify { $0.mqtt(self, didReceiveLight: max(0, 600 + Int.random(in: -40...40))) }
        }

        // 착석 상태 변화: 8초마다, 단 세션이 열려 있을 때만.
        // 세션 중 가끔 잠깐 자리를 비웠다 돌아오는 상황을 흉내.
        schedule(every: 8) { [weak self] in
            guard let self, self.sessionActive else { return }
            self.seated = Int.random(in: 0...3) != 0   // 75% 착석, 25% 잠깐 부재
            let state: SeatState = self.seated ? .seated : .away
            self.notify { $0.mqtt(self, didChangeSeat: state) }
        }

        // 책장 넘김: 6초마다, 세션 + 착석 중일 때만.
        schedule(every: 6) { [weak self] in
            guard let self, self.sessionActive, self.seated else { return }
            self.flipCount += 1
            if let flip = PageFlip(rawMessage: "\(Self.timestamp()),\(self.flipCount)번") {
                self.notify { $0.mqtt(self, didReceivePageFlip: flip) }
            }
        }
    }

    private func schedule(every interval: TimeInterval, _ block: @escaping () -> Void) {
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in block() }
        timers.append(t)
    }

    private func notify(_ body: @escaping (MQTTClientDelegate) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let d = self.delegate else { return }
            body(d)
        }
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: Date())
    }
}
