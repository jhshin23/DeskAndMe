//
//  Book.swift
//  MoSSyDesk
//
//  Core Data 수동 코드젠(NSManagedObject 서브클래스).
//  책 한 권 = 제목 + 그 책에서 감지된 넘김 기록들.
//  (SNS 확장 시 "책별 통계"가 그대로 공유 단위가 된다)
//

import CoreData

@objc(Book)
final class Book: NSManagedObject {
    @NSManaged var title: String
    @NSManaged var createdAt: Date
    @NSManaged var lastReadAt: Date?
    /// true = 책(독서, 넘김 기록). false = 책상에서 한 다른 일(공부·게임 등) —
    /// 시간·세션·순공은 똑같이 재되 넘김/읽기속도는 없음.
    @NSManaged var isReading: Bool
    /// true = 재사용 목록(책장/선택 목록)에 보임. false = 일회성 — 기록·다시보기엔
    /// 남되 목록에는 안 뜸(재입력 필요).
    @NSManaged var listed: Bool
    @NSManaged var flips: Set<FlipRecord>
    @NSManaged var sessions: Set<ReadingSession>
    @NSManaged var segments: Set<ReadingSegment>
}

extension Book {
    static func fetchRequest() -> NSFetchRequest<Book> {
        NSFetchRequest<Book>(entityName: "Book")
    }

    /// 시간순 넘김 기록.
    var orderedFlips: [FlipRecord] {
        flips.sorted { $0.at < $1.at }
    }

    /// 첫 넘김(gap < 0)을 뺀 실제 간격들.
    var gaps: [Double] {
        orderedFlips.map(\.gap).filter { $0 >= 0 }
    }

    /// 평균 간격(초). 간격이 없으면 nil. ※ 빠름/느림 평가는 하지 않는다.
    var averageGap: Double? {
        let g = gaps
        return g.isEmpty ? nil : g.reduce(0, +) / Double(g.count)
    }

    // MARK: - 세션 / 누적 독서 시간 (정확값)

    /// 시작 시각 순 세션들.
    var orderedSessions: [ReadingSession] {
        sessions.sorted { $0.startedAt < $1.startedAt }
    }

    var sessionCount: Int { sessions.count }

    /// 시작 시각 순 독서 구간들("책 펼친 토막").
    var orderedSegments: [ReadingSegment] {
        segments.sorted { $0.startedAt < $1.startedAt }
    }

    /// 정확한 누적 독서 시간(초) = "책 펼친 구간" 길이들의 합.
    /// 세션 통째가 아니라 등록~덮기 구간만 — 등록 전·덮은 뒤는 빠진다.
    /// 구간 기록이 없는 옛 데이터는 세션 길이 합으로 폴백(0으로 사라지지 않게).
    var cumulativeSeconds: Double {
        if segments.isEmpty {
            return sessions.reduce(0) { $0 + $1.duration }
        }
        return segments.reduce(0) { $0 + $1.duration }
    }

    /// 순공시간(초) = 세션 길이 합 − 세션 중 부재중 합. (세션 ≠ 순공)
    var pureStudySeconds: Double {
        sessions.reduce(0) { $0 + $1.focusSeconds }
    }

    var pureStudyText: String {
        Book.durationText(pureStudySeconds)
    }

    /// "1시간 23분 45초" / "23분 45초" / "45초" — 초까지 정확히.
    var cumulativeText: String {
        Book.durationText(cumulativeSeconds)
    }

    /// 책이면 📖, 독서 아닌 활동이면 🗒.
    var kindIcon: String { isReading ? "📖" : "🗒" }
    /// "독서" / "활동" — 시간 라벨 등에 쓰는 표기.
    var kindVerb: String { isReading ? "독서" : "활동" }

    static func durationText(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return "\(h)시간 \(m)분 \(sec)초" }
        if m > 0 { return "\(m)분 \(sec)초" }
        return "\(sec)초"
    }
}
