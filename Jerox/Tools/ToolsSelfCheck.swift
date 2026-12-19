import Foundation

enum ToolsSelfCheck {
    static func run() {
        // Text case & slug
        req(convertTextCase("hello world test", to: .camel) == "helloWorldTest", "camelCase")
        req(convertTextCase("helloWorldTest", to: .snake) == "hello_world_test", "snake_case")
        req(convertTextCase("HelloWorld", to: .kebab) == "hello-world", "kebab-case")
        req(convertTextCase("hello_world", to: .pascal) == "HelloWorld", "PascalCase")
        req(slugify("Hello, Café World! 2026") == "hello-cafe-world-2026", "slugify")
        req(applyTextClean("b\na\na\n", action: .deduplicateLines) == "b\na\n", "dedupe lines")
        req(applyTextClean("hello\u{200B}world", action: .stripInvisible) == "helloworld", "strip invisible")
        req(computeTextStats("One two.\nThree four!").words == 4, "text stats words")

        // Diff
        let diff = computeLineDiff(old: "a\nb", new: "a\nc")
        req(diff.contains { $0.kind == .removed && $0.text == "b" } && diff.contains { $0.kind == .added && $0.text == "c" }, "line diff")

        // JSON & Codegen
        if case .success(let csv) = jsonToCSV("[{\"a\":1,\"b\":\"x\"},{\"a\":2,\"b\":\"y\"}]") {
            req(csv.contains("a,b") && csv.contains("1,x"), "json to csv")
        } else { req(false, "json to csv failed") }
        if case .success(let swift) = jsonToSwiftCodable("{\"user_name\":\"hi\",\"age\":20}", rootName: "User") {
            req(swift.contains("struct User: Codable") && swift.contains("let userName: String"), "json to swift")
        } else { req(false, "json to swift failed") }

        // Codecs
        req(decodeCodec(encodeCodec("Jerox 2026!", kind: .base64), kind: .base64) == .success("Jerox 2026!"), "base64 roundtrip")
        req(decodeCodec(encodeCodec("a+b/c=", kind: .base64URL), kind: .base64URL) == .success("a+b/c="), "base64url roundtrip")
        req(decodeCodec(encodeCodec("hi", kind: .hex), kind: .hex) == .success("hi"), "hex roundtrip")
        req(decodeCodec(encodeCodec("A", kind: .binary), kind: .binary) == .success("A"), "binary roundtrip")

        // AES-GCM
        if case .success(let ct) = aesEncrypt("secret message", passphrase: "pw"),
           case .success(let pt) = aesDecrypt(ct, passphrase: "pw") {
            req(pt == "secret message", "aes roundtrip")
        } else { req(false, "aes roundtrip failed") }

        // CIDR & Cron
        if case .success(let cidr) = calculateCIDR("192.168.1.10/24") {
            req(cidr.network == "192.168.1.0" && cidr.broadcast == "192.168.1.255" && cidr.usableHosts == 254, "cidr /24")
        } else { req(false, "cidr failed") }
        req(explainCron("*/15 * * * *") == "Every 15 minutes", "cron explainer")

        // Color math
        let contrast = wcagContrastRatio(RGBA(r: 1, g: 1, b: 1, a: 1), RGBA(r: 0, g: 0, b: 0, a: 1))
        req(contrast > 20.9 && contrast < 21.1, "wcag black/white")
        req(aspectRatioSimplify(width: 1920, height: 1080) == (16, 9), "aspect ratio simplify")

        // Rename & PDF page ranges
        let renamed = previewRename(names: ["My Photo.png"], rule: RenameRule(prefix: "pre_", caseMode: .slug))
        req(renamed.first?.new == "pre_my-photo.png", "rename preview")
        req(SnippetStore.expand("id={{uuid}}", clipboard: "").hasPrefix("id="), "snippet expand")
    }
}
