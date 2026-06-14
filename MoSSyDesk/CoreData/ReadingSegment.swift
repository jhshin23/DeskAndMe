//
//  ReadingSegment.swift
//  MoSSyDesk
//
//  Core Data 수동 코드젠. 한 세션 안에서 "한 책을 펼쳐 둔 한 토막".
//  책 등록(또는 활성 책이 있는 채로 세션 시작) ~ 책 덮기/세션 종료/다른 책 등록
//  까지가 한 구간. 누적 독서 시간 = 이 구간 길이들의 합(세션 통째가 아니다).
//

import CoreData

@objc(ReadingSegment)
final class ReadingSegment: NSManagedObject {
    @NSManaged var startedAt: Date
    @NSManaged var endedAt: Date?          // nil = 진행 중
    @NSManaged var book: Book?
    @NSManaged var session: ReadingSession?
}

extension ReadingSegment {
    static func fetchRequest() -> NSFetchRequest<ReadingSegment> {
        NSFetchRequest<ReadingSegment>(entityName: "ReadingSegment")
    }

    /// 구간 길이(초). 진행 중이면 지금까지, 끝났으면 정확한 구간.
    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    var isOpen: Bool { endedAt == nil }
}
