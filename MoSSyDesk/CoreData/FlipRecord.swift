//
//  FlipRecord.swift
//  MoSSyDesk
//
//  Core Data 수동 코드젠. 책장 넘김 한 건(어느 책에 속하는지 + 시각 + 간격).
//  ⚠️ flipCount 는 누적 감지 횟수일 뿐 책의 페이지 위치가 아니다.
//     gap < 0 이면 "그 책의 첫 넘김"(이전 간격 없음)을 뜻한다.
//

import CoreData

@objc(FlipRecord)
final class FlipRecord: NSManagedObject {
    @NSManaged var at: Date
    @NSManaged var flipCount: Int64
    @NSManaged var gap: Double
    @NSManaged var book: Book?
    @NSManaged var session: ReadingSession?
}

extension FlipRecord {
    static func fetchRequest() -> NSFetchRequest<FlipRecord> {
        NSFetchRequest<FlipRecord>(entityName: "FlipRecord")
    }
}
