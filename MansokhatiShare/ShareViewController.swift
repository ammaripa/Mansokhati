import UIKit
import UniformTypeIdentifiers

/// Lets the user save any text or link to the history from the iOS share
/// sheet: Share -> "حفظ في منسوخاتي".
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let label = UILabel()
        label.text = "جارٍ الحفظ في منسوخاتي…"
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        saveSharedContent { [weak self] saved in
            DispatchQueue.main.async {
                label.text = saved ? "تم الحفظ ✓" : "لم أجد نصًا لحفظه"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self?.extensionContext?.completeRequest(returningItems: nil)
                }
            }
        }
    }

    private func saveSharedContent(completion: @escaping (Bool) -> Void) {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?
            .compactMap { $0.attachments }
            .flatMap { $0 } ?? []

        guard let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
                || $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        }) else {
            completion(false)
            return
        }

        let typeIdentifier = provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
            ? UTType.plainText.identifier
            : UTType.url.identifier

        provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
            let text: String?
            switch item {
            case let string as String:
                text = string
            case let url as URL:
                text = url.absoluteString
            case let data as Data:
                text = String(data: data, encoding: .utf8)
            default:
                text = nil
            }

            if let text {
                completion(SharedStore.add(text: text))
            } else {
                completion(false)
            }
        }
    }
}
