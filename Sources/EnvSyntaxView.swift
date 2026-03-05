import SwiftUI

struct EnvSyntaxView: View {
    let content: String

    // Monokai colors
    private let bgColor = Color(red: 0.15, green: 0.16, blue: 0.13)       // #272822
    private let commentColor = Color(red: 0.46, green: 0.44, blue: 0.37)  // #75715E
    private let keyColor = Color(red: 0.40, green: 0.85, blue: 0.94)      // #66D9EF
    private let equalsColor = Color(red: 0.97, green: 0.15, blue: 0.41)   // #F92672
    private let stringColor = Color(red: 0.90, green: 0.86, blue: 0.45)   // #E6DB74
    private let numberColor = Color(red: 0.68, green: 0.51, blue: 1.0)    // #AE81FF
    private let boolColor = Color(red: 0.68, green: 0.51, blue: 1.0)      // #AE81FF
    private let urlColor = Color(red: 0.40, green: 0.85, blue: 0.94).opacity(0.7)
    private let varRefColor = Color(red: 1.0, green: 0.47, blue: 0.0)     // #FF7800
    private let plainColor = Color(red: 0.97, green: 0.97, blue: 0.95)    // #F8F8F2
    private let lineNumColor = Color(red: 0.46, green: 0.44, blue: 0.37).opacity(0.5)
    private let gutterColor = Color(red: 0.18, green: 0.19, blue: 0.16)

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            HStack(alignment: .top, spacing: 0) {
                // Line numbers gutter
                VStack(alignment: .trailing, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, _ in
                        Text("\(index + 1)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(lineNumColor)
                            .frame(height: 20)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
                .background(gutterColor)

                // Code content
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        highlightedLine(line)
                            .frame(height: 20, alignment: .leading)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)

                Spacer(minLength: 20)
            }
        }
        .background(bgColor)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .textSelection(.enabled)
    }

    private var lines: [String] {
        content.components(separatedBy: "\n")
    }

    private func highlightedLine(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        // Empty line
        if trimmed.isEmpty {
            return Text(" ")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(plainColor)
        }

        // Comment line
        if trimmed.hasPrefix("#") {
            return Text(line)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(commentColor)
        }

        // KEY=VALUE line
        if let eqRange = line.range(of: "=") {
            let key = String(line[line.startIndex..<eqRange.lowerBound])
            let value = String(line[eqRange.upperBound...])

            var result = Text(key)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(keyColor)
            + Text("=")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(equalsColor)

            result = result + colorizedValue(value)
            return result
        }

        // Fallback
        return Text(line)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(plainColor)
    }

    private func colorizedValue(_ value: String) -> Text {
        let stripped = value.trimmingCharacters(in: .whitespaces)
        let unquoted = stripped.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))

        // Check for inline comment
        let parts = splitInlineComment(value)

        var result: Text

        if unquoted.lowercased() == "true" || unquoted.lowercased() == "false" {
            result = Text(parts.value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(boolColor)
        } else if unquoted.hasPrefix("http://") || unquoted.hasPrefix("https://") ||
                    unquoted.hasPrefix("postgres://") || unquoted.hasPrefix("mysql://") ||
                    unquoted.hasPrefix("redis://") || unquoted.hasPrefix("mongodb://") {
            result = Text(parts.value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(urlColor)
        } else if isNumeric(unquoted) {
            result = Text(parts.value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(numberColor)
        } else if stripped.contains("${") || stripped.contains("$") {
            result = colorizeVarRefs(parts.value)
        } else if stripped.hasPrefix("\"") || stripped.hasPrefix("'") {
            result = Text(parts.value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(stringColor)
        } else {
            result = Text(parts.value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(stringColor)
        }

        if let comment = parts.comment {
            result = result + Text(" " + comment)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(commentColor)
        }

        return result
    }

    private func colorizeVarRefs(_ value: String) -> Text {
        var result = Text("")
        var current = ""
        var i = value.startIndex

        while i < value.endIndex {
            if value[i] == "$" {
                // Flush current
                if !current.isEmpty {
                    result = result + Text(current)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(stringColor)
                    current = ""
                }

                // Parse variable ref
                var varRef = "$"
                let next = value.index(after: i)
                if next < value.endIndex && value[next] == "{" {
                    // ${VAR} style
                    var j = next
                    while j < value.endIndex {
                        varRef.append(value[j])
                        if value[j] == "}" { break }
                        j = value.index(after: j)
                    }
                    i = j < value.endIndex ? value.index(after: j) : value.endIndex
                } else {
                    // $VAR style
                    var j = next
                    while j < value.endIndex && (value[j].isLetter || value[j] == "_" || value[j].isNumber) {
                        varRef.append(value[j])
                        j = value.index(after: j)
                    }
                    i = j
                }
                result = result + Text(varRef)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(varRefColor)
            } else {
                current.append(value[i])
                i = value.index(after: i)
            }
        }

        if !current.isEmpty {
            result = result + Text(current)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(stringColor)
        }

        return result
    }

    private func isNumeric(_ s: String) -> Bool {
        guard !s.isEmpty else { return false }
        return Double(s) != nil
    }

    private func splitInlineComment(_ value: String) -> (value: String, comment: String?) {
        // Look for # that's not inside quotes
        var inSingle = false
        var inDouble = false
        for (idx, char) in value.enumerated() {
            if char == "'" && !inDouble { inSingle.toggle() }
            if char == "\"" && !inSingle { inDouble.toggle() }
            if char == "#" && !inSingle && !inDouble && idx > 0 {
                let splitIdx = value.index(value.startIndex, offsetBy: idx)
                return (String(value[..<splitIdx]), String(value[splitIdx...]))
            }
        }
        return (value, nil)
    }
}
