import Foundation
import Testing
@testable import Core

@Test(arguments: [0, -1, Int.min])
func nonpositiveReplayLimitsDiscardOutput(limit: Int) {
    var replay = TerminalReplay(limit: limit)
    replay.append(Data("output".utf8))
    #expect(replay.snapshot.isEmpty)
}

@Test func replayTracksModesAfterCanceledControlString() {
    for cancellation: UInt8 in [24, 26] {
        var replay = TerminalReplay(limit: 3)
        replay.append(Data("\u{1b}]unfinished".utf8))
        replay.append(Data([cancellation]))
        replay.append(Data("\u{1b}[?1000hAAAAAA".utf8))
        #expect(replay.snapshot == Data("\u{1b}[?1000hAAA".utf8))
    }
}

@Test func retainedTerminalRestoresScrollingModesAfterHistoryRollsOver() {
    var replay = TerminalReplay(limit: 12)
    replay.append(Data("\u{1b}[?1049h\u{1b}[?1000;1006h".utf8))
    replay.append(Data(repeating: 65, count: 24))
    #expect(String(decoding: replay.snapshot, as: UTF8.self) == "\u{1b}[?1000h\u{1b}[?1006h\u{1b}[?1049hAAAAAAAAAAAA")
    replay.append(Data("\u{1b}[?1049l\u{1b}[?1000;1006l".utf8))
    replay.append(Data(repeating: 66, count: 24))
    #expect(replay.snapshot == Data(repeating: 66, count: 12))
}

@Test(arguments: [80, 88, 94, 95] as [UInt8])
func retainedTerminalKeepsBELInsideNonOSCStrings(introducer: UInt8) {
    var replay = TerminalReplay(limit: 4)
    replay.append(Data([27, introducer, 65, 7]))
    // This apparent mode change is payload until the string terminator arrives.
    replay.append(Data("\u{1b}[?1000h".utf8))
    replay.append(Data("\u{1b}\\done".utf8))
    #expect(replay.snapshot == Data("done".utf8))
}

@Test func retainedTerminalAcceptsBELAsOSCTerminator() {
    var replay = TerminalReplay(limit: 4)
    replay.append(Data("\u{1b}]title\u{7}\u{1b}[?1000hdone".utf8))
    #expect(replay.snapshot == Data("\u{1b}[?1000hdone".utf8))
}

@Test func replayDoesNotStartInsideUTF8Character() {
    var replay = TerminalReplay(limit: 3)
    replay.append(Data("😀ab".utf8))
    #expect(replay.snapshot == Data("ab".utf8))
}
