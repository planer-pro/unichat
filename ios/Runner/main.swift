import UIKit
import Flutter

@main
struct Runner: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  var body: some Scene {
    WindowGroup {
      UIViewRepresentable { _ in
        let flutterViewController = FlutterViewController()
        return flutterViewController
      }
    }
  }
}
