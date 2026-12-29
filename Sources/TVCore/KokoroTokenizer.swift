import Foundation

/// Disabled in the video-only custom player. Keep signatures for legacy callers,
/// with no tokenizer model, normalization rules or speech engine integration.
public final class KokoroTokenizer: @unchecked Sendable {
    public init(folder: URL) throws { throw KokoroError.unavailable }
    public func tokens(_ text: String) -> [Int32] { [] }
    public func normalized(_ text: String) -> String { text }
}
