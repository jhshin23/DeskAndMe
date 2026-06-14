//
//  MQTTModels.swift
//  MoSSyDesk
//
//  작년 MoSSy 라즈베리파이(mqtt-fin.py)가 쓰는 MQTT 토픽/메시지를
//  iOS 쪽 타입으로 그대로 옮긴 정의들.
//
//  [받는 토픽]
//   ultrasonic    : 거리(cm), 0.5초마다 ("12.3")
//   light         : 조도값, 0.2초마다 ("420")
//   seat/state    : "착석중" / "부재중" (retained)
//   shadowOnBook  : "2026-05-18 14:03:11,3번"  (시각, 누적 페이지 넘김)
//   authResult    : 인증 결과 (아래 AuthResult 참고)
//
//  [보내는 토픽]
//   authReq       : "setDistanceAuth" | "notUse" | "inputAuth:<제목>" | "checkAuth"
//

import Foundation

/// 작년 파이 코드에 박혀 있는 토픽 문자열. 한 곳에서만 관리한다.
enum MQTTTopic {
    static let ultrasonic   = "ultrasonic"
    static let light        = "light"
    static let seatState    = "seat/state"
    static let shadowOnBook = "shadowOnBook"
    static let authResult   = "authResult"
    static let authReq      = "authReq"

    /// 연결 직후 구독하는 토픽들. seat/state 는 제외 — 원작 mqttio.js 처럼
    /// 착석 인증 성공 후에만 구독하고, 떠나기 인증 성공 시 구독 해제한다.
    static let connectSubscriptions = [ultrasonic, light, shadowOnBook, authResult]
}

// 유저/뷰어는 로그인이나 앱 모드로 나누지 않는다. 원작 desk.html 처럼
// "로그인 없는 단일 공유 화면" 하나를 모두가 본다. 역할 분리는 오직
// 물리(숨) 인증으로만 성립하는 개념적 분리다 — 누구나 요청은 보낼 수 있지만,
// 책상 앞 사람이 실제로 숨 인증을 통과해야만 상태가 바뀐다(원격 위조 불가).

/// 공부 세션 상태. 착석 인증 성공 ~ 떠나기 인증 성공 구간만 .active.
///
/// 원작 mqttio.js 가 sitting_Authed 에서 seat/state 를 구독하고
/// away_Authed 에서 구독 해제하는 것과 1:1로 대응한다.
/// .idle 일 때는 착석중/부재중 자체를 관찰하지 않는다.
enum SessionState {
    case idle      // 세션 없음 — 착석중/부재중을 보지 않음
    case active    // 세션 열림 — seat/state 관찰
}

/// 착석 상태. 파이는 한글 문자열("착석중"/"부재중")로 보낸다.
enum SeatState: String {
    case seated = "착석중"
    case away   = "부재중"

    var displayText: String {
        switch self {
        case .seated: return "착석중 🟢"
        case .away:   return "부재중 ⚪️"
        }
    }
}

/// shadowOnBook 메시지 한 건. "2026-05-18 14:03:11,3번" 형식을 파싱.
///
/// ⚠️ `count` 는 파이의 flip_cnt — "감지된 넘김의 누적 횟수"일 뿐,
///    책의 몇 페이지인지(위치)는 알 수 없다. 이 데이터의 용도는
///    **독서 페이스(넘기는 속도/리듬) 감지**다.
struct PageFlip: Equatable {
    let timeText: String
    /// 감지된 넘김 누적 횟수(페이지 위치 아님).
    let count: Int

    init?(rawMessage: String) {
        let parts = rawMessage.split(separator: ",", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        self.timeText = parts[0].trimmingCharacters(in: .whitespaces)
        // "3번" → 3
        let digits = parts[1].filter(\.isNumber)
        guard let n = Int(digits) else { return nil }
        self.count = n
    }
}

/// 앱 → 파이 인증 요청. payload 문자열은 작년 desk.html 버튼과 1:1로 맞췄다.
enum AuthRequest {
    case startSitting              // "인증해서 착석 시작하기"
    case leave                     // "인증해서 떠나기"
    case inputBookTitle(String)    // "인증해서 책 제목 입력하기"
    case closeBook                 // "인증해서 책 덮기" (원작에 없던 신규)
    case checkBreath               // "숨 인증요청"

    var payload: String {
        switch self {
        case .startSitting:            return "setDistanceAuth"
        case .leave:                   return "notUse"
        case .inputBookTitle(let t):   return "inputAuth:\(t)"
        case .closeBook:               return "closeBook"
        case .checkBreath:             return "checkAuth"
        }
    }
}

/// 파이 → 앱 인증 결과(authResult 토픽). mqttio.js의 분기 그대로 옮김.
enum AuthResult: Equatable {
    case breathSuccess             // "success"
    case breathFail                // "fail"
    case bookTitleAccepted(String) // "Book title:<제목>"
    case bookTitleRejected         // "reject"
    case sittingAuthed             // "sitting_Authed"
    case sittingNotAuthed          // "sitting_notAuthed"
    case awayAuthed                // "away_Authed"
    case awayNotAuthed             // "away_notAuthed"
    case bookClosed                // "book_closed"        (신규)
    case bookCloseNotAuthed        // "book_close_notAuthed"(신규)
    case unknown(String)

    init(rawMessage: String) {
        switch rawMessage {
        case "success":            self = .breathSuccess
        case "fail":               self = .breathFail
        case "reject":             self = .bookTitleRejected
        case "sitting_Authed":     self = .sittingAuthed
        case "sitting_notAuthed":  self = .sittingNotAuthed
        case "away_Authed":        self = .awayAuthed
        case "away_notAuthed":     self = .awayNotAuthed
        case "book_closed":        self = .bookClosed
        case "book_close_notAuthed": self = .bookCloseNotAuthed
        default:
            if rawMessage.hasPrefix("Book title:") {
                let title = String(rawMessage.dropFirst("Book title:".count))
                    .trimmingCharacters(in: .whitespaces)
                self = .bookTitleAccepted(title)
            } else {
                self = .unknown(rawMessage)
            }
        }
    }

    var userText: String {
        switch self {
        case .breathSuccess:            return "숨 인증 성공"
        case .breathFail:               return "숨 인증 실패"
        case .bookTitleAccepted(let t): return "책 제목 등록: \(t)"
        case .bookTitleRejected:        return "책 제목 거부됨"
        case .sittingAuthed:            return "착석 인증 성공"
        case .sittingNotAuthed:         return "착석 인증 실패"
        case .awayAuthed:               return "떠나기 인증 성공"
        case .awayNotAuthed:            return "떠나기 인증 실패"
        case .bookClosed:               return "책 덮기 완료"
        case .bookCloseNotAuthed:       return "책 덮기 인증 실패"
        case .unknown(let s):           return "알 수 없음: \(s)"
        }
    }
}
