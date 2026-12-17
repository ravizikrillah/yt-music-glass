import Foundation

private enum WebAssetLoader {
    static func loadResource(name: String, ext: String) -> String {
        if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Web"),
           let text = try? String(contentsOf: url, encoding: .utf8)
        {
            return text
        }
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let text = try? String(contentsOf: url, encoding: .utf8)
        {
            return text
        }

        // Dev / swift-test fallback: resolve Resources/Web relative to Sources/WebAssets.swift
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let devURL = repoRoot
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("Web", isDirectory: true)
            .appendingPathComponent("\(name).\(ext)")
        if let text = try? String(contentsOf: devURL, encoding: .utf8) {
            return text
        }
        return ""
    }

    static func jsStringLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let wrapped = String(data: data, encoding: .utf8),
              wrapped.count >= 2
        else {
            return "\"\""
        }
        return String(wrapped.dropFirst().dropLast())
    }
}

enum ThemeStyles {
    static var appleGlassCSS: String {
        WebAssetLoader.loadResource(name: "theme-glass", ext: "css")
    }

    static var installerScript: String {
        let cssLiteral = WebAssetLoader.jsStringLiteral(appleGlassCSS)
        let installer = WebAssetLoader.loadResource(name: "theme-installer", ext: "js")
        return "window.__YTMG_GLASS_CSS__ = \(cssLiteral);\n\(installer)"
    }
}

enum WebBridgeScript {
    static var source: String {
        WebAssetLoader.loadResource(name: "bridge", ext: "js")
    }
}
