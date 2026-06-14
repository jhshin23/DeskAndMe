//
//  MainTabBarController.swift
//  MoSSyDesk
//
//  좌우 스와이프로 탭 이동(홈↔유저↔뷰어↔책장↔설정). 로그인 아님 — 단순 이동.
//  푸시된 상세(예: 책장→책 페이스)에서는 탭 스와이프를 끄고 뒤로가기를 우선한다.
//

import UIKit

final class MainTabBarController: UITabBarController, UIGestureRecognizerDelegate {

    override func viewDidLoad() {
        super.viewDidLoad()
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            swipe.direction = direction
            swipe.delegate = self
            view.addGestureRecognizer(swipe)
        }
    }

    @objc private func handleSwipe(_ g: UISwipeGestureRecognizer) {
        let count = viewControllers?.count ?? 0
        guard count > 0 else { return }
        // 왼쪽으로 스와이프 → 다음 탭, 오른쪽 → 이전 탭
        let next = g.direction == .left ? selectedIndex + 1 : selectedIndex - 1
        guard next >= 0, next < count else { return }
        selectedIndex = next
    }

    // 상세 화면이 푸시돼 있으면(스택 깊이>1) 탭 스와이프 비활성 → 뒤로가기와 충돌 방지
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        if let nav = selectedViewController as? UINavigationController {
            return nav.viewControllers.count <= 1
        }
        return true
    }

    // 세로 스크롤/테이블과 동시 인식 허용(가로 스와이프라 실제 충돌은 적음)
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
