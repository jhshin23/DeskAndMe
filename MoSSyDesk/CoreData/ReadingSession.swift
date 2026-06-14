//
//  ReadingSession.swift
//  MoSSyDesk
//
//  Core Data 수동 코드젠. 공부 세션 한 건 = 착석 인증 성공 ~ 떠나기 인증 성공.
//  이 구간이 곧 "실제로 읽은 시간"의 단위다(세션 사이 빈 시간은 독서 아님).
//

import CoreData

@objc(ReadingSession)
final class ReadingSession: NSManagedObject {
    @NSManaged var startedAt: Date
    @NSManaged var endedAt: Date?          // nil = 진행 중
    @NSManaged var awaySeconds: Double     // 세션 중 부재중(자리 비움) 누적 초
    @NSManaged var book: Book?
    @NSManaged var flips: Set<FlipRecord>
    @NSManaged var checks: Set<LivenessCheck>
    @NSManaged var segments: Set<ReadingSegment>
}

extension ReadingSession {
    static func fetchRequest() -> NSFetchRequest<ReadingSession> {
        NSFetchRequest<ReadingSession>(entityName: "ReadingSession")
    }

    /// 세션 길이(초). 진행 중이면 지금까지, 끝났으면 정확한 구간.
    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    /// 순공시간(초) = 세션 길이 − 세션 중 부재중 시간. 착석=공부로 본다.
    var focusSeconds: TimeInterval {
        max(0, duration - awaySeconds)
    }

    var isOpen: Bool { endedAt == nil }

    /// 이 세션 중 뷰어 숨 인증 점검 성공/실패 횟수.
    var checkSuccessCount: Int { checks.filter { $0.success }.count }
    var checkFailCount: Int { checks.filter { !$0.success }.count }

    /// 시각 순 점검 기록(언제 점검했고 응답했는지).
    var orderedChecks: [LivenessCheck] { checks.sorted { $0.at < $1.at } }
}
