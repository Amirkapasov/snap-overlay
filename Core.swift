import AppKit
import ImageIO
import Security

enum Config {
    static let service = "local.snap-telegram"
    #if TESTING
    static let env = ProcessInfo.processInfo.environment
    static let folder = URL(fileURLWithPath: env["SNAP_DIR"]!)
    static let defaults = UserDefaults(suiteName: env["SNAP_SUITE"]!)!
    #else
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Снимки экрана")
    static let defaults = UserDefaults.standard
    #endif
}

enum KeyStore {
    private static func query(account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: Config.service, kSecAttrAccount: account]
    }
    static func load(account: String) -> String? {
        #if TESTING
        return Config.env["SNAP_" + account.uppercased().replacingOccurrences(of: "-", with: "_")]
        #else
        var q = query(account: account)
        q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
        #endif
    }
    static func save(_ value: String, account: String) -> Bool {
        SecItemDelete(query(account: account) as CFDictionary)
        var q = query(account: account)
        q[kSecValueData] = Data(value.utf8)
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}

enum VisionClient {
    static let prompt = "Посмотри на изображение. Найди номер текущего вопроса (например 19) и верни ТОЛЬКО ответ в формате <номер>.<буква>, например 19.b. Если номера нет, верни только букву. Без пояснений."

    static func ask(imageData: Data, mime: String, done: @escaping (Result<String, Error>) -> Void) {
        let b64 = imageData.base64EncodedString()
        if let key = KeyStore.load(account: "anthropic-key"), !key.isEmpty {
            askAnthropic(key: key, b64: b64, mime: mime, done: done)
            return
        }
        if let key = KeyStore.load(account: "openai-key"), !key.isEmpty {
            askOpenAI(key: key, b64: b64, mime: mime, done: done)
            return
        }
        done(.failure(NSError(domain: "VisionClient", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не задан API-ключ"])))
    }

    private static func askAnthropic(key: String, b64: String, mime: String, done: @escaping (Result<String, Error>) -> Void) {
        let base = (KeyStore.load(account: "anthropic-base") ?? "https://api.anthropic.com")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let model = KeyStore.load(account: "anthropic-model") ?? "claude-sonnet-4-5"
        guard let url = URL(string: "\(base)/v1/messages") else { return }

        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 512,
            "reasoning": ["effort": "none"],
            "temperature": 0.0,
            "system": prompt,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image", "source": ["type": "base64", "media_type": mime, "data": b64]],
                    ["type": "text", "text": "Ответь коротко."]
                ]
            ]]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: req) { data, _, err in
            if let err { return DispatchQueue.main.async { done(.failure(err)) } }
            guard let data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let blocks = obj["content"] as? [[String: Any]] else {
                return DispatchQueue.main.async {
                    done(.failure(NSError(domain: "VisionClient", code: 2, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ API"])))
                }
            }
            let text = blocks.compactMap { $0["text"] as? String }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { done(.success(text)) }
        }.resume()
    }

    private static func askOpenAI(key: String, b64: String, mime: String, done: @escaping (Result<String, Error>) -> Void) {
        let base = (KeyStore.load(account: "openai-base") ?? "https://api.openai.com/v1")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let model = KeyStore.load(account: "openai-model") ?? "gpt-4o-mini"
        guard let url = URL(string: "\(base)/chat/completions") else { return }

        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 512,
            "reasoning": ["effort": "none"],
            "temperature": 0.0,
            "messages": [
                ["role": "system", "content": prompt],
                ["role": "user", "content": [
                    ["type": "text", "text": "Ответь коротко."],
                    ["type": "image_url", "image_url": ["url": "data:\(mime);base64,\(b64)"]]
                ]]
            ]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err { return DispatchQueue.main.async { done(.failure(err)) } }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard let data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return DispatchQueue.main.async {
                    done(.failure(NSError(domain: "VisionClient", code: code, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code)"])))
                }
            }
            if let errObj = obj["error"] as? [String: Any] {
                let msg = (errObj["message"] as? String) ?? "Ошибка API"
                return DispatchQueue.main.async {
                    done(.failure(NSError(domain: "VisionClient", code: code, userInfo: [NSLocalizedDescriptionKey: "\(code): \(msg)"])))
                }
            }
            let choices = obj["choices"] as? [[String: Any]]
            let msg = choices?.first?["message"] as? [String: Any]
            var text = ""
            if let s = msg?["content"] as? String {
                text = s
            } else if let parts = msg?["content"] as? [[String: Any]] {
                text = parts.compactMap { $0["text"] as? String }.joined()
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                let finish = (choices?.first?["finish_reason"] as? String) ?? "empty"
                return DispatchQueue.main.async {
                    done(.failure(NSError(domain: "VisionClient", code: code, userInfo: [NSLocalizedDescriptionKey: "Пусто (\(finish))"])))
                }
            }
            DispatchQueue.main.async { done(.success(text)) }
        }.resume()
    }
}

enum Screenshot {
    static func isScreenshot(_ data: Data) -> Bool {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil),
              let m = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let exif = m[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return false }
        return exif[kCGImagePropertyExifUserComment] as? String == "Screenshot"
    }
}

final class Watcher {
    var onShot: ((Data, String) -> Void)?
    private var change = NSPasteboard.general.changeCount
    private var seen: Set<String>
    private var tick = 0

    init() { seen = Set(Self.files()) }

    private static func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: Config.folder.path)) ?? [])
            .filter { !$0.hasPrefix(".") && $0.lowercased().hasSuffix(".png") }
    }

    func poll(paused: Bool) {
        let p = NSPasteboard.general
        if p.changeCount != change {
            change = p.changeCount
            let types = p.types ?? []
            let remote = types.contains(NSPasteboard.PasteboardType("com.apple.is-remote-clipboard"))
            if !paused, !remote, types.contains(.png), let d = p.data(forType: .png), Screenshot.isScreenshot(d) {
                onShot?(d, "image/png")
            }
        }
        tick += 1
        guard tick % 4 == 0 else { return }
        for name in Self.files() where !seen.contains(name) {
            seen.insert(name)
            let url = Config.folder.appendingPathComponent(name)
            if !paused, let d = try? Data(contentsOf: url), Screenshot.isScreenshot(d) { onShot?(d, "image/png") }
        }
    }
}
