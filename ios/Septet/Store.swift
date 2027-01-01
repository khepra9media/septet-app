import UIKit
import SwiftUI
import StoreKit
import SafariServices
import WebKit

/// Apple in-app purchase for Septet Annual Access.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    /// Must match the subscription's Product ID in App Store Connect.
    static let productID = "septet_annual_access"

    // Check that both pages load before you submit.
    static let privacyURL = URL(string: "https://khepra9media.com/privacy-policy/")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    @Published private(set) var product: Product?
    @Published private(set) var isActive = false
    @Published var message: String?

    var onChange: (() -> Void)?
    private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil else { return }
        updates = Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await refresh()
            }
        }
        Task {
            await loadProduct()
            await refresh()
        }
    }

    func loadProduct() async {
        product = try? await Product.products(for: [Self.productID]).first
        onChange?()
    }

    func refresh() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                active = true
            }
        }
        isActive = active
        onChange?()
    }

    func purchase() async {
        message = nil
        if product == nil { await loadProduct() }
        guard let product = product else {
            message = "The store is not available. Check your connection and try again."
            return
        }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
            case .success(.unverified):
                message = "Apple could not verify this purchase."
            case .pending:
                message = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "Purchase failed. Try again."
        }
    }

    func restore() async {
        message = nil
        do {
            try await AppStore.sync()
        } catch {
            message = "Restore failed. Try again."
            return
        }
        await refresh()
        message = isActive ? "Your access is restored." : "No active subscription found."
    }

    /// Routes the web page's Subscribe and Restore buttons to Apple.
    static var bridgeScript: WKUserScript {
        let source = """
        window.triggerUnlock = function () { window.webkit.messageHandlers.iap.postMessage('purchase'); };
        window.restorePurchase = function () { window.webkit.messageHandlers.iap.postMessage('restore'); };
        window.redeemGiftCode = function () {};
        """
        return WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
    }

    /// Makes the web page match what Apple says the user owns.
    var accessScript: String {
        let price = product?.displayPrice ?? "$6.99"
        let quotedPrice = (try? JSONEncoder().encode([price]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[\"$6.99\"]"
        return """
        (function (active, price) {
          var key = 'septet_unlocked_v1';
          var changed = (localStorage.getItem(key) === '1') !== active;
          if (active) { localStorage.setItem(key, '1'); } else { localStorage.removeItem(key); }
          function clean() {
            document.querySelectorAll('.gift-toggle, #gift-code-row, #gift-code-msg').forEach(function (e) { e.style.display = 'none'; });
            var legal = 'Payment is charged to your Apple ID. The subscription renews each year unless you cancel at least 24 hours before it ends. Manage it in your Apple ID settings.';
            document.querySelectorAll('.gate-legal').forEach(function (e) { if (e.textContent !== legal) { e.textContent = legal; } });
            var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            var node;
            while ((node = walker.nextNode())) {
              if (node.parentNode.tagName !== 'SCRIPT' && node.nodeValue.indexOf('$4.99') !== -1) {
                node.nodeValue = node.nodeValue.split('$4.99').join(price);
              }
            }
          }
          if (!window.septetObserver) {
            window.septetObserver = new MutationObserver(function () { window.septetClean(); });
            window.septetObserver.observe(document.body, { childList: true, subtree: true });
          }
          window.septetClean = clean;
          if (changed && typeof window.render === 'function') { window.render(); }
          clean();
        })(\(isActive), \(quotedPrice)[0]);
        """
    }
}

struct PaywallView: View {
    @ObservedObject var store: Store
    let close: () -> Void
    let open: (URL) -> Void
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Septet Annual Access")
                    .font(.title.bold())
                Text("Dream Log, Neteru profiles, Sacred Calendar, Activity Tracker, sharing and Year Overview.")
                    .multilineTextAlignment(.center)
                Text(store.product.map { "\($0.displayPrice) per year" } ?? "Loading price...")
                    .font(.title2)

                if store.isActive {
                    Text("Your access is active.")
                } else {
                    Button("Subscribe") { run { await store.purchase() } }
                        .font(.headline)
                        .disabled(busy || store.product == nil)
                }
                Button("Restore Purchases") { run { await store.restore() } }
                    .disabled(busy)

                if let message = store.message {
                    Text(message).multilineTextAlignment(.center)
                }

                Text("Payment is charged to your Apple ID. The subscription renews each year unless you cancel at least 24 hours before it ends. Manage or cancel in your Apple ID settings.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 24) {
                    Button("Privacy Policy") { open(Store.privacyURL) }
                    Button("Terms of Use") { open(Store.termsURL) }
                }
                .font(.footnote)
                Button("Close", action: close)
            }
            .padding(24)
        }
        .task { if store.product == nil { await store.loadProduct() } }
    }

    private func run(_ work: @escaping () async -> Void) {
        busy = true
        Task {
            await work()
            busy = false
        }
    }
}

extension ViewController {
    func showPaywall() {
        guard presentedViewController == nil else { return }
        Store.shared.message = nil
        weak var host: UIViewController?
        let view = PaywallView(
            store: Store.shared,
            close: { host?.dismiss(animated: true) },
            open: { url in host?.present(SFSafariViewController(url: url), animated: true) }
        )
        let controller = UIHostingController(rootView: view)
        host = controller
        present(controller, animated: true)
    }

    func restorePurchases() {
        Task {
            await Store.shared.restore()
            let alert = UIAlertController(title: nil, message: Store.shared.message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    func syncAccess() {
        guard let host = Septet.webView.url?.host, host.hasSuffix("khepra9media.com") else { return }
        Septet.webView.evaluateJavaScript(Store.shared.accessScript)
    }
}
