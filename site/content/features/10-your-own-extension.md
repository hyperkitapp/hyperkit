<!-- label: Your own -->
# Your own extension, in your app

Dictation and purchases come with Hyperkit. What only your product wants, you
write in your own app: a small Swift class, and an object on `window` that
your pages look for like any browser feature.

## A barcode at the pickup counter

The grocery app has orders to collect. The customer opens the order at the
counter, the page shows its barcode, and the scanner can't read it because the
phone is dimmed. A web page can't turn a screen up. The app can.

Here is the whole extension:

```swift
import Hyperkit
import UIKit
import WebKit

final class ShopBrightness: ShellExtension {
    static let kind = "shop-brightness"
    nonisolated static func available(in bundle: Bundle) -> Bool { true }

    static let script = """
    window.shopBrightness = {
      set: (level) => window.webkit.messageHandlers.shell
        .postMessage({kind: "shop-brightness", level: level})
    };
    """

    private weak var page: WKWebView?
    init(page: WKWebView) { self.page = page }

    func receive(_ message: [String: Any]) {
        guard let level = message["level"] as? Double else { return }
        page?.window?.windowScene?.screen.brightness = level
    }
}
```

Name it before the app makes its stack:

```swift
configuration.extensions = [ShopBrightness.self]
```

## The page asks for it

The order's page looks for the object, and offers the button only where there
is something behind it:

```js
if (window.shopBrightness) {
  brighter.hidden = false
  brighter.onclick = () => window.shopBrightness.set(1)
}
```

Every screen the app opens has it: a pushed page, a sheet, another tab.

## A name nobody else will take

An extension's `kind` has a hyphen in it. Hyperkit's own never do, so a later
release can't take your name, and yours can't take one of its messages. A name
without one is not offered.

Once an app is on someone's phone, its server has to keep speaking to it. Add
to an extension's messages, and never rename one.

## Do you need one?

Often not. A tab, a button, a sheet or a menu is an attribute on the page. A
link that should do something native, such as sign-in with Google, is an
interceptor. An extension is for when the page and the device have something to
say to each other. [How extensions work](../../../docs/extensions.md) has the
whole contract, with answers and events.

## In a browser

There is no `window.shopBrightness`, so the button stays hidden, and the
customer turns the screen up by hand.
