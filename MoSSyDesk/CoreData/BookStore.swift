//
//  BookStore.swift
//  MoSSyDesk
//
//  Core Data 스택 + 책/세션/넘김 영속성. 작년 네트워킹 매니저처럼 싱글톤.
//
//  MQTT 허브를 구독해서:
//   - authResult 가 bookTitleAccepted(제목) → 그 책을 "읽을 책"으로 선택(없으면 생성).
//     ※ 책상 숨 인증을 통과한 경우에만 오는 메시지(목록에서 골라도 인증 필요).
//   - sessionState 변화 → ReadingSession 시작(.active)/종료(.idle) 영속화.
//   - pageFlip 도착 → 진행 중 세션 + 활성 책이 있을 때만 FlipRecord 저장.
//
//  화면이 어느 탭이든 항상 기록되도록 SceneDelegate 에서 영구 옵저버로 등록한다.
//

import CoreData

final class BookStore {

    static let shared = BookStore()

    let container: NSPersistentContainer
    var context: NSManagedObjectContext { container.viewContext }

    /// 현재 "읽을 책"으로 선택된 책(이름만 정한 단계 포함).
    private(set) var activeBook: Book?

    /// 진행 중인 공부 세션(착석~떠나기). 없으면 nil.
    private(set) var currentSession: ReadingSession?

    /// 현재 부재중 구간 시작 시각(순공시간 계산용). nil = 착석 중/모름.
    private var awaySince: Date?

    /// 진행 중인 "책 펼친 구간"(세션 안에서 한 책에 독서 시간이 쌓이는 토막).
    /// 없으면 nil. 활성 책+세션이 둘 다 있어야 열린다.
    private var currentSegment: ReadingSegment?

    /// 제목별 "독서 아님 / 목록 저장" 의사. 인증 보내기 직전 UI 가 적어두고,
    /// 인증 결과(bookTitleAccepted)가 그 제목으로 돌아오면 적용·소비한다.
    /// (MQTT/파이는 안 건드림 — 체크 의사는 앱 안에서만 기억)
    private struct PendingFlags { var isReading: Bool; var listed: Bool }
    private var pendingFlags: [String: PendingFlags] = [:]

    /// 활성 책이 바뀌었을 때 화면 갱신용 콜백.
    var onActiveBookChanged: ((Book?) -> Void)?

    private init() {
        container = NSPersistentContainer(name: "Model")
        // 모델이 진화하므로 경량 마이그레이션 켜둠(엔티티/옵셔널 관계 추가는 호환).
        if let desc = container.persistentStoreDescriptions.first {
            desc.shouldMigrateStoreAutomatically = true
            desc.shouldInferMappingModelAutomatically = true
        }
        container.loadPersistentStores { _, error in
            if let error { print("⚠️ Core Data 로드 실패: \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        closeDanglingSessions()
        closeDanglingSegments()
        restoreActiveBook()
    }

    // 안 덮은 책은 앱을 재실행해도 이어지도록 제목을 UserDefaults 에 기억한다.
    // (선택 상태 기억일 뿐 — 독서 기록은 여전히 착석 세션 인증을 거쳐야 쌓인다)
    private let activeBookKey = "activeBookTitle"

    private func restoreActiveBook() {
        guard let title = UserDefaults.standard.string(forKey: activeBookKey) else { return }
        let req = Book.fetchRequest()
        req.predicate = NSPredicate(format: "title ==[c] %@", title)
        req.fetchLimit = 1
        activeBook = (try? context.fetch(req))?.first
    }

    // MARK: - 조회

    func allBooks() -> [Book] {
        let req = Book.fetchRequest()
        req.sortDescriptors = [
            NSSortDescriptor(key: "lastReadAt", ascending: false),
            NSSortDescriptor(key: "createdAt", ascending: false),
        ]
        return (try? context.fetch(req)) ?? []
    }

    /// 모든 세션(다시보기/통계용). 시작 시각 순.
    func allSessions() -> [ReadingSession] {
        let req = ReadingSession.fetchRequest()
        req.sortDescriptors = [NSSortDescriptor(key: "startedAt", ascending: true)]
        return (try? context.fetch(req)) ?? []
    }

    /// 앱이 꺼졌다 켜졌을 때 닫히지 않은 세션을 정리(마지막 넘김 시각으로 종료).
    private func closeDanglingSessions() {
        let req = ReadingSession.fetchRequest()
        req.predicate = NSPredicate(format: "endedAt == nil")
        for s in (try? context.fetch(req)) ?? [] {
            s.endedAt = s.flips.map(\.at).max() ?? s.startedAt
        }
        save()
    }

    /// 닫히지 않은 독서 구간 정리(세션이 닫혔으면 그 종료 시각으로).
    private func closeDanglingSegments() {
        let req = ReadingSegment.fetchRequest()
        req.predicate = NSPredicate(format: "endedAt == nil")
        for seg in (try? context.fetch(req)) ?? [] {
            seg.endedAt = seg.session?.endedAt ?? seg.startedAt
        }
        save()
    }

    // MARK: - 책 선택

    private static func normKey(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// UI 가 인증을 보내기 직전, 이 제목의 종류(독서/활동)와 목록 저장 여부를 적어둔다.
    func notePending(title: String, isReading: Bool, listed: Bool) {
        pendingFlags[Self.normKey(title)] = PendingFlags(isReading: isReading, listed: listed)
    }

    /// 제목으로 "읽을 책/할 일"을 선택(대소문자 무시 매칭, 없으면 생성).
    /// ※ 이름만 정한 것 — 아직 독서/활동 중이 아니다.
    @discardableResult
    func activate(title rawTitle: String) -> Book {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let req = Book.fetchRequest()
        req.predicate = NSPredicate(format: "title ==[c] %@", title)
        req.fetchLimit = 1

        let book: Book
        if let found = (try? context.fetch(req))?.first {
            book = found
        } else {
            book = Book(context: context)
            book.title = title
            book.createdAt = Date()
            book.listed = false                     // 새 책 기본은 일회성; pending이 켜면 저장.
        }
        // UI 가 적어둔 의사가 있으면 적용·소비. listed는 ratchet — 한 번 저장되면
        // 같은 책 다시 등록할 때 토글 끄고 와도 책장에서 빠지지 않음(원치 않는 강등 방지).
        if let p = pendingFlags.removeValue(forKey: Self.normKey(title)) {
            book.isReading = p.isReading
            book.listed = book.listed || p.listed
        }
        activeBook = book
        UserDefaults.standard.set(book.title, forKey: activeBookKey)   // 재실행 지속
        // 세션이 먼저 시작됐고 아직 책이 안 정해졌다면 이 세션에 책을 붙인다.
        if let s = currentSession, s.book == nil { s.book = book }
        // 세션 중이라면 독서 구간을 이 책으로 전환(이전 책 구간 닫고 새로 연다).
        if currentSession != nil {
            closeSegment()
            openSegment()
        }
        save()
        onActiveBookChanged?(book)
        return book
    }

    /// 책 덮기 — 책상 숨 인증 통과(bookClosed) 시에만 호출된다.
    /// 활성 책 해제: 세션은 유지(다른 작업 가능), 이후 넘김은 어느 책에도 안 쌓임.
    /// 이미 쌓인 기록은 그대로 보존.
    private func closeBook() {
        guard let book = activeBook else { return }
        closeSegment()                 // 펼친 구간 닫기 — 여기까지가 이 책 독서 시간
        book.lastReadAt = Date()
        activeBook = nil
        UserDefaults.standard.removeObject(forKey: activeBookKey)   // 덮었으니 지속 해제
        save()
        onActiveBookChanged?(nil)
    }

    // MARK: - 세션 경계

    private func startSession() {
        guard currentSession == nil else { return }
        let s = ReadingSession(context: context)
        s.startedAt = Date()
        s.awaySeconds = 0
        s.book = activeBook            // 아직 없으면 nil — activate 시 붙음
        currentSession = s
        awaySince = nil                // 세션 시작 = 착석으로 간주
        save()
        openSegment()                  // 복원된 활성 책이 있으면 구간도 함께 시작
    }

    private func endSession() {
        guard let s = currentSession else { return }
        flushAwayInterval(into: s)     // 부재중인 채로 끝나면 그 구간까지 합산
        closeSegment()                 // 세션 끝 = 펼친 구간도 끝
        s.endedAt = Date()
        currentSession = nil
        save()
    }

    // MARK: - 독서 구간 (책별 정확한 독서 시간)

    /// 활성 책 + 진행 중 세션이 있고, 착석 중(부재 아님)이며 열린 구간이 없을
    /// 때만 새 구간 시작. (부재중엔 독서 시간을 세지 않는다 — 자동 멈춤)
    private func openSegment() {
        guard currentSegment == nil,
              awaySince == nil,
              let book = activeBook,
              let session = currentSession else { return }
        let seg = ReadingSegment(context: context)
        seg.startedAt = Date()
        seg.book = book
        seg.session = session
        currentSegment = seg
        save()
    }

    /// 열린 구간이 있으면 닫는다(여기까지가 그 책의 독서 시간).
    private func closeSegment() {
        guard let seg = currentSegment else { return }
        seg.endedAt = Date()
        currentSegment = nil
        save()
    }

    /// 열린 부재 구간이 있으면 지금까지를 세션 부재시간에 더하고 닫는다.
    private func flushAwayInterval(into session: ReadingSession?) {
        guard let since = awaySince else { return }
        session?.awaySeconds += Date().timeIntervalSince(since)
        awaySince = nil
    }

    // MARK: - 넘김 기록

    private func recordFlip(_ flip: PageFlip) {
        guard let book = activeBook else { return }            // 읽을 책 미지정
        guard book.isReading else { return }                   // 독서 아닌 활동은 넘김 안 쌓음
        guard let session = currentSession else { return }     // 독서 세션 밖이면 버림

        let now = Date()
        // 같은 책의 직전 넘김 시각으로 간격 계산.
        let lastReq = FlipRecord.fetchRequest()
        lastReq.predicate = NSPredicate(format: "book == %@", book)
        lastReq.sortDescriptors = [NSSortDescriptor(key: "at", ascending: false)]
        lastReq.fetchLimit = 1
        let prev = (try? context.fetch(lastReq))?.first

        let record = FlipRecord(context: context)
        record.at = now
        record.flipCount = Int64(flip.count)
        record.gap = prev.map { now.timeIntervalSince($0.at) } ?? -1   // 첫 넘김 = -1
        record.book = book
        record.session = session

        book.lastReadAt = now
        save()
    }

    func save() {
        guard context.hasChanges else { return }
        do { try context.save() }
        catch { print("⚠️ Core Data 저장 실패: \(error)") }
    }
}

// MARK: - MQTT 연동 (영구 옵저버)

extension BookStore: MQTTObserver {
    func appMQTT(didReceiveAuthResult result: AuthResult) {
        switch result {
        case .bookTitleAccepted(let title):
            activate(title: title)
        case .breathSuccess, .breathFail:
            recordLivenessCheck(success: result == .breathSuccess)
        case .bookClosed:
            closeBook()
        default:
            break
        }
    }

    /// 뷰어 숨 인증 요청의 결과(성공/실패)를 영속화. 책과 무관, 세션에만 연결.
    private func recordLivenessCheck(success: Bool) {
        let check = LivenessCheck(context: context)
        check.at = Date()
        check.success = success
        check.session = currentSession
        save()
    }

    func appMQTT(didChangeSession state: SessionState) {
        switch state {
        case .active: startSession()
        case .idle:   endSession()
        }
    }

    /// 세션 중 착석↔부재 전환으로 순공시간(부재 제외)을 누적하고,
    /// 독서 구간도 부재중엔 멈췄다가 다시 앉으면 재개한다(독서시간 뻥튀기 방지).
    /// (didChangeSeat 는 세션 active 일 때만, 파이가 안정시간으로 디바운스한 신뢰값)
    func appMQTT(didChangeSeat state: SeatState) {
        switch state {
        case .away:
            if awaySince == nil { awaySince = Date() }      // 부재 구간 시작
            closeSegment()                                   // 자리 비우면 독서 시간 멈춤
        case .seated:
            flushAwayInterval(into: currentSession)          // 부재 구간 종료·합산
            openSegment()                                    // 다시 앉으면 독서 시간 재개
            save()
        }
    }

    func appMQTT(didReceivePageFlip flip: PageFlip) {
        recordFlip(flip)
    }
}
