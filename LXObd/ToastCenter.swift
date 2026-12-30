import SwiftUI

/// 全局轻量提示（顶部玻璃胶囊，2.5 秒自动消失）
@MainActor
final class ToastCenter: ObservableObject {
    @Published var message: String?
    private var work: DispatchWorkItem?

    func show(_ msg: String) {
        work?.cancel()
        message = msg
        let w = DispatchWorkItem { [weak self] in
            self?.message = nil
        }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
    }
}
