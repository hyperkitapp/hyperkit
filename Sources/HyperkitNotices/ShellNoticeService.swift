#if os(iOS)
import Foundation
import UserNotifications

/// Opens a sealed notice before it is shown. An app's notification service
/// extension is this class and nothing more:
///
///     final class NotificationService: ShellNoticeService {}
///
/// One that cannot be opened is shown as it was sent, which says only that
/// there is something to see.
open class ShellNoticeService: UNNotificationServiceExtension {
    private var show: ((UNNotificationContent) -> Void)?
    private var content: UNNotificationContent?

    open override func didReceive(_ request: UNNotificationRequest, withContentHandler show: @escaping (UNNotificationContent) -> Void) {
        self.show = show
        content = request.content
        show(Self.opened(request.content, keys: NoticeKeys().all()))
    }

    open override func serviceExtensionTimeWillExpire() {
        if let show, let content { show(content) }
    }

    static func opened(_ content: UNNotificationContent, keys: [Data]) -> UNNotificationContent {
        guard let shell = content.userInfo["shell"] as? [String: Any],
              let id = shell["id"] as? String,
              let box = (shell["box"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let notice = SealedNotice.open(box, id: id, keys: keys),
              let new = content.mutableCopy() as? UNMutableNotificationContent
        else { return content }
        new.title = notice.title
        new.body = notice.body
        new.threadIdentifier = notice.thread ?? notice.path ?? ""
        var opened: [String: Any] = ["id": id]
        opened["path"] = notice.path
        opened["server"] = notice.server
        new.userInfo["shell"] = opened
        return new
    }
}
#endif
