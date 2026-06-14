//
//  RealMQTTClient.swift
//  MoSSyDesk
//
//  CocoaMQTT로 실제 라즈베리파이(Mosquitto 브로커)에 붙는 클라이언트.
//
//  ⚠️ 오늘은 하드웨어가 없고 SPM 패키지도 아직 안 받았을 수 있으므로
//     `#if canImport(CocoaMQTT)`로 감싼다. 패키지가 추가/해결되면 자동으로
//     실제 구현이 켜지고, 그 전엔 "연결 실패"만 알리는 더미로 동작한다.
//
//  내일 파이가 살아나면: 설정 탭에서 파이 IP 입력 → AppMQTT.switchToReal(host:)
//  파이 쪽 준비: mosquitto.conf 에  listener 1883 0.0.0.0  /  allow_anonymous true
//

import Foundation

#if canImport(CocoaMQTT)
import CocoaMQTT

final class RealMQTTClient: MQTTClient {

    weak var delegate: MQTTClientDelegate?
    private(set) var isConnected = false
    var brokerHost: String
    var brokerPort: UInt16

    private var mqtt: CocoaMQTT?

    init(host: String, port: UInt16 = 1883) {
        self.brokerHost = host
        self.brokerPort = port
    }

    func connect() {
        let clientID = "MoSSyDesk-iOS-\(Int.random(in: 1000...9999))"
        let mqtt = CocoaMQTT(clientID: clientID, host: brokerHost, port: brokerPort)
        mqtt.keepAlive = 30
        mqtt.autoReconnect = true
        mqtt.delegate = self
        self.mqtt = mqtt
        _ = mqtt.connect()
    }

    func disconnect() {
        mqtt?.disconnect()
        mqtt = nil
        isConnected = false
        onMain { $0.mqtt(self, didChangeConnection: false) }
    }

    func requestAuth(_ request: AuthRequest) {
        mqtt?.publish(MQTTTopic.authReq, withString: request.payload, qos: .qos0)
    }

    // MARK: - 메시지 라우팅 (작년 mqttio.js onMessageArrived 와 동일한 분기)

    private func route(topic: String, message: String) {
        switch topic {
        case MQTTTopic.ultrasonic:
            if let cm = Double(message) {
                onMain { $0.mqtt(self, didReceiveDistance: cm) }
            }
        case MQTTTopic.light:
            if let v = Int(Double(message) ?? Double.nan) ?? Int(message) {
                onMain { $0.mqtt(self, didReceiveLight: v) }
            }
        case MQTTTopic.seatState:
            if let state = SeatState(rawValue: message.trimmingCharacters(in: .whitespacesAndNewlines)) {
                onMain { $0.mqtt(self, didChangeSeat: state) }
            }
        case MQTTTopic.shadowOnBook:
            if let flip = PageFlip(rawMessage: message) {
                onMain { $0.mqtt(self, didReceivePageFlip: flip) }
            }
        case MQTTTopic.authResult:
            let result = AuthResult(rawMessage: message)
            // 원작 mqttio.js 와 동일: 착석 인증 성공 시 seat/state 구독 시작,
            // 떠나기 인증 성공 시 구독 해제. (세션 구간에서만 관찰)
            switch result {
            case .sittingAuthed:
                mqtt?.subscribe(MQTTTopic.seatState, qos: .qos0)
            case .awayAuthed:
                mqtt?.unsubscribe(MQTTTopic.seatState)
            default:
                break
            }
            onMain { $0.mqtt(self, didReceiveAuthResult: result) }
        default:
            break
        }
    }

    private func onMain(_ body: @escaping (MQTTClientDelegate) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let d = self.delegate else { return }
            body(d)
        }
    }
}

extension RealMQTTClient: CocoaMQTTDelegate {
    func mqtt(_ mqtt: CocoaMQTT, didConnectAck ack: CocoaMQTTConnAck) {
        guard ack == .accept else { return }
        isConnected = true
        onMain { $0.mqtt(self, didChangeConnection: true) }
        // 연결 직후엔 seat/state 를 제외하고 구독(원작 onConnect 와 동일 취지).
        // seat/state 는 착석 인증 성공 후 route(...) 에서 구독한다.
        for topic in MQTTTopic.connectSubscriptions {
            mqtt.subscribe(topic, qos: .qos0)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didReceiveMessage message: CocoaMQTTMessage, id: UInt16) {
        route(topic: message.topic, message: message.string ?? "")
    }

    func mqttDidDisconnect(_ mqtt: CocoaMQTT, withError err: Error?) {
        isConnected = false
        onMain { $0.mqtt(self, didChangeConnection: false) }
    }

    // 사용하지 않는 콜백들(프로토콜 요구사항 충족용)
    func mqtt(_ mqtt: CocoaMQTT, didPublishMessage message: CocoaMQTTMessage, id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didPublishAck id: UInt16) {}
    func mqtt(_ mqtt: CocoaMQTT, didSubscribeTopics success: NSDictionary, failed: [String]) {}
    func mqtt(_ mqtt: CocoaMQTT, didUnsubscribeTopics topics: [String]) {}
    func mqttDidPing(_ mqtt: CocoaMQTT) {}
    func mqttDidReceivePong(_ mqtt: CocoaMQTT) {}
}

#else

// CocoaMQTT 패키지가 아직 없을 때 쓰는 더미. 컴파일은 되지만 항상 연결 실패.
final class RealMQTTClient: MQTTClient {
    weak var delegate: MQTTClientDelegate?
    private(set) var isConnected = false
    var brokerHost: String
    var brokerPort: UInt16

    init(host: String, port: UInt16 = 1883) {
        self.brokerHost = host
        self.brokerPort = port
    }

    func connect() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.mqtt(self, didChangeConnection: false)
            print("⚠️ CocoaMQTT 패키지가 아직 없습니다. SPM 의존성 해결 후 다시 빌드하세요.")
        }
    }
    func disconnect() {}
    func requestAuth(_ request: AuthRequest) {}
}

#endif
