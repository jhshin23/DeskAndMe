//
//  LivenessCheck.swift
//  MoSSyDesk
//
//  뷰어가 보낸 "숨 인증 요청(checkAuth)"의 결과 한 건.
//  뷰어→유저 점검의 증거 — 유저가 숨으로 응답했는지(success) 못 했는지.
//  ※ 책과 무관하다(독서 외 다른 작업도 있으니까). 작업 세션에만 연결된다.
//

import CoreData

@objc(LivenessCheck)
final class LivenessCheck: NSManagedObject {
    @NSManaged var at: Date
    @NSManaged var success: Bool
    @NSManaged var session: ReadingSession?
}

extension LivenessCheck {
    static func fetchRequest() -> NSFetchRequest<LivenessCheck> {
        NSFetchRequest<LivenessCheck>(entityName: "LivenessCheck")
    }
}
