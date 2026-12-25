// Harness kiểm thử engine XKey (không cần Xcode/XCTest).
//   xkeycheck corpus <file.csv>        → chạy corpus Telex như CorpusRegressionTests (in số ca đạt theo bucket)
//   xkeycheck type <chuỗi>…            → gõ thử từng chuỗi, in kết quả
//   xkeycheck cases <file.tsv>         → mỗi dòng "input<TAB>expected", in ca sai, thoát 1 nếu có ca sai
// Biến môi trường XKEY_KEYMAP: đường dẫn keymap để nạp trước khi chạy (nếu bản vá hỗ trợ).
@testable import XKey
import Foundation

func commitWord(_ engine: VNEngine, boundary: Character) -> String {
    let wordBefore = engine.getCurrentWord()
    let r = engine.processWordBreak(character: boundary)
    let emitted = r.newCharacters.map { $0.unicode(codeTable: .unicode) }.joined()
    guard !emitted.isEmpty else { return wordBefore }
    return emitted.hasSuffix(String(boundary)) ? String(emitted.dropLast()) : emitted
}

func replay(_ input: String, engine: VNEngine) -> String {
    engine.reset()
    var out = ""
    for ch in input {
        if let kc = VietnameseData.keyCode(for: ch), !VNEngine.isWordBreak(character: ch, inputMethod: .telex) {
            _ = engine.processKey(character: ch, keyCode: kc, isUppercase: ch.isUppercase)
        } else {
            out += commitWord(engine, boundary: ch)
            out.append(ch)
        }
    }
    out += commitWord(engine, boundary: " ")
    return out
}

func matches(_ output: String, _ expected: String) -> Bool {
    output == expected || expected.components(separatedBy: " / ").contains(output)
}

func parseCSV(_ text: String) -> [[String]] {
    var rows: [[String]] = [], row: [String] = [], field = "", inQuotes = false
    let s = Array(text.unicodeScalars); var i = 0
    while i < s.count {
        let c = s[i]
        if inQuotes {
            if c == "\"" {
                if i + 1 < s.count, s[i + 1] == "\"" { field.unicodeScalars.append("\""); i += 2; continue }
                inQuotes = false; i += 1; continue
            }
            field.unicodeScalars.append(c); i += 1; continue
        }
        switch c {
        case "\"": inQuotes = true
        case ",": row.append(field); field = ""
        case "\r": break
        case "\n": row.append(field); field = ""; rows.append(row); row = []
        default: field.unicodeScalars.append(c)
        }
        i += 1
    }
    if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
    return rows
}

func makeEngine() -> VNEngine {
    let e = VNEngine()
    configure(e)
    return e
}

let args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else { print("usage: xkeycheck corpus|type|cases …"); exit(2) }
switch cmd {
case "corpus":
    let text = try! String(contentsOfFile: args[1], encoding: .utf8)
    let rows = parseCSV(text)
    let h = rows[0]
    let ii = h.firstIndex(of: "input")!, ei = h.firstIndex(of: "expected_output")!, bi = h.firstIndex(of: "expected_behavior")!
    let known: Set<String> = ["transform", "restore_raw", "keep_as_typed", "cancel_keep_composed"]
    let engine = makeEngine()
    var pass = [String: Int](), total = [String: Int](), fails: [String] = []
    for f in rows.dropFirst() where f.count > max(ii, ei, bi) && known.contains(f[bi]) {
        total[f[bi], default: 0] += 1
        let out = replay(f[ii], engine: engine)
        if matches(out, f[ei]) { pass[f[bi], default: 0] += 1 } else { fails.append("\(f[bi])\t\(f[ii])\t\(f[ei])\t\(out)") }
    }
    for b in total.keys.sorted() { print("CORPUS \(b): \(pass[b] ?? 0)/\(total[b]!)") }
    if let p = ProcessInfo.processInfo.environment["XKEY_FAILS"] { try! fails.joined(separator: "\n").write(toFile: p, atomically: true, encoding: .utf8) }
case "type":
    let engine = makeEngine()
    for s in args.dropFirst() { print("\(s)\t→ \(replay(s, engine: engine))") }
case "cases":
    let engine = makeEngine()
    var bad = 0, n = 0
    for line in try! String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n") {
        if line.hasPrefix("#") || line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
        let p = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard p.count >= 2 else { continue }
        n += 1
        let out = replay(p[0], engine: engine)
        if !matches(out, p[1]) { bad += 1; print("FAIL  \(p[0])  → \(out)   (mong đợi \(p[1]))") }
    }
    print("\(n - bad)/\(n) ca đạt")
    exit(bad == 0 ? 0 : 1)
default:
    print("lệnh không biết: \(cmd)"); exit(2)
}
