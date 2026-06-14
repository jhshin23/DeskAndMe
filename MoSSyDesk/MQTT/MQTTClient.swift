//
//  MQTTClient.swift
//  MoSSyDesk
//
//  2계층 구조:
//   1) MQTTClient (트랜스포트) — 진짜 CocoaMQTT 또는 Mock. 토픽 송수신만 담당.
//      이벤트는 MQTTClientDelegate(단일 델리게이트)로 올린다.
//   2) AppMQTT (앱 허브) — 트랜스포트의 유일한 델리게이트.
//      역할(유저/뷰어)·세션 상태를 한 곳에서 관리하고, 여러 화면(MQTTObserver)에
//      멀티캐스트한다. (탭마다 delegate 를 가로채던 문제 제거)
//
//  델리게이트/옵저버 패턴은 작년 수업의 UITextFieldDelegate 등과 같은 구조다.
//

import Foundation

// MARK: - 트랜스포트 계층

/// 트랜스포트가 올리는 저수준 이벤트. 항상 메인 스레드에서 호출된다.
protocol MQTTClientDelegate: AnyObject {
    func mqtt(_ client: MQTTClient, didChangeConnection connected: Bool)
    func mqtt(_ client: MQTTClient, didReceiveDistance cm: Double)
    func mqtt(_ client: MQTTClient, didReceiveLight value: Int)
    func mqtt(_ client: MQTTClient, didChangeSeat state: SeatState)
    func mqtt(_ client: MQTTClient, didReceivePageFlip flip: PageFlip)
    func mqtt(_ client: MQTTClient, didReceiveAuthResult result: AuthResult)
}

/// 화면이 의존하는 트랜스포트 인터페이스. 구현: RealMQTTClient / MockMQTTClient.
protocol MQTTClient: AnyObject {
    var delegate: MQTTClientDelegate? { get set }
    var isConnected: Bool { get }
    var brokerHost: String { get set }
    var brokerPort: UInt16 { get set }

    func connect()
    func disconnect()
    func requestAuth(_ request: AuthRequest)
}

// MARK: - 앱 허브 계층

/// 화면이 구독하는 앱 수준 이벤트. 전부 기본 구현이 있어 필요한 것만 채우면 된다.
protocol MQTTObserver: AnyObject {
    func appMQTT(didChangeConnection connected: Bool)
    func appMQTT(didReceiveDistance cm: Double)
    func appMQTT(didReceiveLight value: Int)
    func appMQTT(didChangeSeat state: SeatState)
    func appMQTT(didReceivePageFlip flip: PageFlip)
    func appMQTT(didReceiveAuthResult result: AuthResult)
    func appMQTT(didChangeSession state: SessionState)
    /// 인증 요청을 보냈고, 책상에서의 물리 숨인증을 기다리는 중인지.
    func appMQTT(didChangeAuthPending pending: Bool)
}

extension MQTTObserver {
    func appMQTT(didChangeConnection connected: Bool) {}
    func appMQTT(didReceiveDistance cm: Double) {}
    func appMQTT(didReceiveLight value: Int) {}
    func appMQTT(didChangeSeat state: SeatState) {}
    func appMQTT(didReceivePageFlip flip: PageFlip) {}
    func appMQTT(didReceiveAuthResult result: AuthResult) {}
    func appMQTT(didChangeSession state: SessionState) {}
    func appMQTT(didChangeAuthPending pending: Bool) {}
}

/// 앱 전역 단일 허브(작년 네트워킹 매니저 싱글톤과 같은 감각).
/// 오늘은 하드웨어가 없으므로 Mock 을 기본으로 둔다.
final class AppMQTT: MQTTClientDelegate {

    static let shared = AppMQTT()

    // MARK: 상태

    private(set) var client: MQTTClient

    private(set) var sessionState: SessionState = .idle {
        didSet { broadcast { $0.appMQTT(didChangeSession: self.sessionState) } }
    }

    /// 신뢰 가능한 착석 상태. 파이가 안정 시간(10회 연속 일치)으로 디바운스해
    /// publish한 값만 들어온다. nil = 아직 확실한 관찰 없음(세션 시작 전 등).
    private(set) var seatState: SeatState?

    /// 자리에 없는 게 확실한가(= 세션 진행 중인데 신뢰값이 부재중).
    var isReliablyAway: Bool { sessionState == .active && seatState == .away }

    /// 숨 인증 요청 가능 조건: 세션이 진행 중이고(착석 인증 완료) 부재중이 아님.
    /// 세션도 없이(착석 인증 전) 숨 인증이 성립하면 안 된다.
    var canRequestBreath: Bool { sessionState == .active && seatState != .away }

    /// 인증 요청 후 물리 숨인증 대기 중인지.
    private(set) var isAuthPending = false {
        didSet { broadcast { $0.appMQTT(didChangeAuthPending: self.isAuthPending) } }
    }

    var isConnected: Bool { client.isConnected }

    // MARK: 옵저버 레지스트리(약한 참조 멀티캐스트)

    private struct WeakBox { weak var obj: MQTTObserver? }
    private var observers: [WeakBox] = []

    func addObserver(_ o: MQTTObserver) {
        observers.removeAll { $0.obj == nil }
        guard !observers.contains(where: { $0.obj === o }) else { return }
        observers.append(WeakBox(obj: o))
    }

    func removeObserver(_ o: MQTTObserver) {
        observers.removeAll { $0.obj == nil || $0.obj === o }
    }

    private func broadcast(_ body: (MQTTObserver) -> Void) {
        observers.removeAll { $0.obj == nil }
        observers.forEach { if let o = $0.obj { body(o) } }
    }

    // MARK: 초기화 / 전환

    private init() {
        self.client = MockMQTTClient()
        self.client.delegate = self
    }

    func connect()    { client.connect() }
    func disconnect() { client.disconnect() }

    /// 인증 요청 전송(로그인/모드 없음 — 누구나 보낼 수 있다).
    /// 성공 여부는 오직 책상 앞 사람이 물리적으로 숨 인증을 통과하는지에 달려 있다.
    /// → 보내고 나서 "물리 응답 대기" 상태로 두고, 결과가 오면 푼다.
    @discardableResult
    func requestAuth(_ request: AuthRequest) -> Bool {
        // 세션 전(착석 인증 안 함)이거나 부재중이면 숨 인증 요청은 무의미 → 차단.
        if case .checkBreath = request, !canRequestBreath { return false }
        isAuthPending = true
        client.requestAuth(request)
        return true
    }

    /// 실제 파이(브로커)로 전환. 기본 1883 포트.
    func switchToReal(host: String, port: UInt16 = 1883) {
        client.disconnect()
        client = RealMQTTClient(host: host, port: port)
        client.delegate = self
        resetSession()
        client.connect()
    }

    /// Mock 으로 전환(오프라인 개발/시연 리허설).
    func switchToMock() {
        client.disconnect()
        client = MockMQTTClient()
        client.delegate = self
        resetSession()
        client.connect()
    }

    private func resetSession() {
        sessionState = .idle
        isAuthPending = false
        seatState = nil          // 세션 끝/끊김 → 신뢰값 없음
    }

    // MARK: Mock 전용 데모 제어(설정 탭에서 사용)

    var isUsingMock: Bool { client is MockMQTTClient }

    /// true 면 Mock 의 모든 인증이 실패한다(= "책상에 사람 없음/원격 위조" 시연).
    var mockSimulatesAuthFailure: Bool {
        get { (client as? MockMQTTClient)?.simulateAuthFailure ?? false }
        set { (client as? MockMQTTClient)?.simulateAuthFailure = newValue }
    }

    // MARK: - MQTTClientDelegate (트랜스포트 → 허브 → 옵저버)

    func mqtt(_ client: MQTTClient, didChangeConnection connected: Bool) {
        if !connected { resetSession() }
        broadcast { $0.appMQTT(didChangeConnection: connected) }
    }

    func mqtt(_ client: MQTTClient, didReceiveDistance cm: Double) {
        broadcast { $0.appMQTT(didReceiveDistance: cm) }
    }

    func mqtt(_ client: MQTTClient, didReceiveLight value: Int) {
        broadcast { $0.appMQTT(didReceiveLight: value) }
    }

    func mqtt(_ client: MQTTClient, didChangeSeat state: SeatState) {
        // 세션이 열려 있을 때만 착석/부재가 의미를 가진다.
        guard sessionState == .active else { return }
        seatState = state
        broadcast { $0.appMQTT(didChangeSeat: state) }
    }

    func mqtt(_ client: MQTTClient, didReceivePageFlip flip: PageFlip) {
        broadcast { $0.appMQTT(didReceivePageFlip: flip) }
    }

    func mqtt(_ client: MQTTClient, didReceiveAuthResult result: AuthResult) {
        isAuthPending = false
        // 세션 경계 = 물리 숨인증 성공한 착석/떠나기 인증.
        switch result {
        case .sittingAuthed: sessionState = .active
        case .awayAuthed:    sessionState = .idle
        default: break
        }
        broadcast { $0.appMQTT(didReceiveAuthResult: result) }
    }
}
