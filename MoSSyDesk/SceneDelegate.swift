//
//  SceneDelegate.swift
//  MoSSyDesk
//
//  앱 전역에서 공유하는 MQTT 클라이언트를 만들고, 4개 탭을 코드로 구성한다.
//  (오늘은 하드웨어가 없어 Mock 클라이언트를 사용. 내일 파이가 살아나면
//   설정 탭에서 브로커 IP만 넣고 "실제 연결"로 전환하면 된다.)
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = makeTabBarController()
        self.window = window
        window.makeKeyAndVisible()

        // BookStore 를 영구 옵저버로 등록 — 어느 탭에 있든 인증된 책에
        // 넘김이 자동 저장되도록(Core Data). 싱글톤이라 계속 살아 있다.
        AppMQTT.shared.addObserver(BookStore.shared)

        // 자동 연결하지 않음 — 사용자가 설정 탭에서 명시적으로 파이/Mock 선택.
    }

    private func makeTabBarController() -> UITabBarController {
        // 홈을 가운데(index 2)에 두고 진입점으로. 양옆에 역할이 온다.
        let books = BooksViewController()
        books.tabBarItem = UITabBarItem(title: "책장",
                                        image: UIImage(systemName: "books.vertical"),
                                        tag: 0)

        let user = UserViewController()
        user.tabBarItem = UITabBarItem(title: "책상 인증",
                                       image: UIImage(systemName: "hand.raised"),
                                       tag: 1)

        let home = HomeViewController()
        home.tabBarItem = UITabBarItem(title: "시스템 상태",
                                       image: UIImage(systemName: "gauge"),
                                       tag: 2)

        let viewer = ViewerViewController()
        viewer.tabBarItem = UITabBarItem(title: "책상 점검",
                                         image: UIImage(systemName: "checkmark.shield"),
                                         tag: 3)

        let settings = SettingsViewController()
        settings.tabBarItem = UITabBarItem(title: "센서 연결",
                                           image: UIImage(systemName: "antenna.radiowaves.left.and.right"),
                                           tag: 4)

        let tab = MainTabBarController()
        tab.viewControllers = [
            UINavigationController(rootViewController: books),
            UINavigationController(rootViewController: user),
            UINavigationController(rootViewController: home),
            UINavigationController(rootViewController: viewer),
            UINavigationController(rootViewController: settings),
        ]
        tab.selectedIndex = 2          // 진입점 = 가운데 홈
        return tab
    }
}
