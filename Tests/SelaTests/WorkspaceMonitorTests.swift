import XCTest
import SelaCore
@testable import Sela

final class WorkspaceMonitorTests: XCTestCase {
    func testOnDeviceClassifierCompletesOnShortBuffer() async {
        let result = await SoundFilter.classify([Float](repeating: 0, count: 8000))
        XCTAssertNotNil(result)
    }

    @MainActor
    private func speech(_ workspace: Workspace, _ text: String, at start: Double) {
        let line = Line(text, speaker: "Sistem", language: "id", seconds: Int(start))
        workspace.receiveSpeech(line, chunk: AudioChunk(source: "Sistem", start: start, samples: [], end: start + 2))
    }

    @MainActor
    func testRepeatedConversationsAndQuit() async throws {
        let store = try Archive(path: ":memory:")
        let app = Workspace(store: store)
        app.meeting.notes = "Previous manual meeting"
        XCTAssertTrue(app.prepareMonitor(MonitorOptions()))
        app.phase = .standby
        app.checkForSilence(at: 1900)
        XCTAssertEqual(try store.all().count, 1)
        speech(app, "Besok kirim laporan", at: 2000)
        let first = app.meeting.id
        XCTAssertEqual(app.phase, .live)
        XCTAssertEqual(app.meeting.lines.first?.seconds, 0)
        XCTAssertEqual(app.meeting.notes, "")
        app.checkForSilence(at: 2181.9)
        XCTAssertEqual(app.phase, .live)
        speech(app, "Ketemu pukul tiga", at: 2181.95)
        app.checkForSilence(at: 2182)
        XCTAssertEqual(app.phase, .live)
        app.checkForSilence(at: 2364)
        XCTAssertEqual(app.phase, .standby)
        XCTAssertTrue(app.monitoring)
        XCTAssertEqual(app.meeting.duration, 184)
        XCTAssertTrue(app.meeting.summary.contains("Besok"))
        XCTAssertEqual(app.panel, 2)
        app.checkForSilence(at: 2450)
        XCTAssertEqual(try store.all().count, 2)

        speech(app, "Sesi kedua", at: 2500)
        XCTAssertNotEqual(app.meeting.id, first)
        XCTAssertEqual(app.meeting.lines.count, 1)
        await app.finishBeforeQuit()
        XCTAssertFalse(app.monitoring)
        XCTAssertTrue(app.idle)
        let history = try store.all()
        XCTAssertEqual(history.count, 3)
        XCTAssertTrue(history.contains { $0.summary.contains("Sesi kedua") && !$0.summary.contains("Besok") })
        XCTAssertTrue(history.contains { $0.id == first && $0.summary.contains("pukul tiga") })
        speech(app, "After stop", at: 3000)
        XCTAssertEqual(app.meeting.lines.count, 1)
    }

    @MainActor
    func testOptOutAndNoCloudWhileAIOff() async throws {
        let app = Workspace(store: try Archive(path: ":memory:"))
        var options = MonitorOptions()
        options.useAssistant = true
        XCTAssertTrue(app.prepareMonitor(options))
        XCTAssertEqual(app.monitor?.useAssistant, false)
        app.phase = .standby
        speech(app, "Hanya lokal", at: 2)
        app.checkForSilence(at: 184)
        XCTAssertTrue(app.pendingSummaries.isEmpty)
        XCTAssertTrue(app.meeting.summary.contains("Hanya lokal"))
        await app.finishBeforeQuit()

        options.summarize = false
        XCTAssertTrue(app.prepareMonitor(options))
        app.phase = .standby
        speech(app, "Tanpa ringkasan", at: 3)
        await app.finishBeforeQuit()
        XCTAssertEqual(app.meeting.summary, "")
        XCTAssertEqual(app.meeting.duration, 2)
    }

    @MainActor
    func testConsentRevocationAndDelayedDecode() async throws {
        let app = Workspace(store: try Archive(path: ":memory:"))
        var options = MonitorOptions()
        options.useAssistant = true
        app.ai = true
        app.automatic = true
        app.translation = "id"
        XCTAssertTrue(app.prepareMonitor(options))
        XCTAssertEqual(app.monitor?.useAssistant, true)
        XCTAssertFalse(app.automatic)
        XCTAssertTrue(app.translation.isEmpty)
        app.phase = .standby
        speech(app, "Bagian pertama", at: 0)
        app.ai = false
        app.ai = true
        XCTAssertEqual(app.monitor?.useAssistant, false)
        speech(app, "Bagian berikut", at: 182)
        XCTAssertEqual(app.history.first?.lines.count, 1)
        XCTAssertEqual(app.meeting.lines.first?.seconds, 0)
        XCTAssertEqual(app.meeting.lines.first?.text, "Bagian berikut")
        XCTAssertTrue(app.pendingSummaries.isEmpty)
        await app.finishBeforeQuit()
    }
}
