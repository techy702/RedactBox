// Future.swift — hooks for features deferred from this round. Nothing here runs yet.
//
// FUTURE(OCR): One-click PII scan.
//   1. Capture each display with SCScreenshotManager (Screen Recording; same permission as Blur).
//   2. Run Vision VNRecognizeTextRequest (.accurate, on-device only, no network).
//   3. Match each recognized line against PIIPatterns below (+ Luhn check for cards).
//   4. Convert observation boundingBoxes → screen rects, preview them, "Cover all" →
//      BoxManager.shared.create(frame:style: .black), optionally pinned to the window underneath.
//   Images live in memory for the scan only and are never written anywhere.
//
// FUTURE(Flash Redact / pre-flight check): before recording, briefly outline every box and
//   pinned window, warn if a pinned window vanished or a non-solid style is covering text.
//
// FUTURE(text-line snapping): ⌥-hover a text line and snap a strip to it via AXUIElement
//   (needs Accessibility) — the only feature planned that would need that permission.
enum PIIPatterns {
    static let all: [String: String] = [
        "email": #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
        "ipv4": #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#,
        "card": #"\b(?:\d[ -]?){13,19}\b"#,
        "anthropicKey": #"sk-ant-[A-Za-z0-9_-]{10,}"#,
        "openaiKey": #"sk-[A-Za-z0-9]{20,}"#,
        "githubToken": #"gh[pousr]_[A-Za-z0-9]{20,}"#,
        "awsKey": #"AKIA[0-9A-Z]{16}"#,
    ]
}
