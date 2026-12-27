import Foundation

// Shared with the media pack.

struct WhisperSegment: Equatable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}

func formatTimestampSRT(_ seconds: TimeInterval, separator: String = ",") -> String {
    let ms = max(0, Int((seconds * 1000).rounded()))
    let h = ms / 3_600_000
    let m = (ms % 3_600_000) / 60_000
    let s = (ms % 60_000) / 1000
    let rem = ms % 1000
    return String(format: "%02d:%02d:%02d%@%03d", h, m, s, separator, rem)
}

func formatSRT(_ segments: [WhisperSegment]) -> String {
    segments.enumerated().map { idx, seg in
        "\(idx + 1)\n\(formatTimestampSRT(seg.start, separator: ",")) --> \(formatTimestampSRT(seg.end, separator: ","))\n\(seg.text)"
    }.joined(separator: "\n\n")
}

func formatVTT(_ segments: [WhisperSegment]) -> String {
    let body = segments.map { seg in
        "\(formatTimestampSRT(seg.start, separator: ".")) --> \(formatTimestampSRT(seg.end, separator: "."))\n\(seg.text)"
    }.joined(separator: "\n\n")
    return body.isEmpty ? "WEBVTT\n" : "WEBVTT\n\n\(body)"
}

/// Joins segments and drops whisper's non-speech markers such as "[BLANK_AUDIO]" or "(music)".
func whisperText(_ segments: [String]) -> String {
    segments
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { segment in
            guard let first = segment.first, let last = segment.last else { return false }
            return !((first == "[" && last == "]") || (first == "(" && last == ")"))
        }
        .joined(separator: " ")
}
