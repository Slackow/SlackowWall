import Testing

@testable import SlackowWall

struct FunctionKeyModeTests {
    @Test func restoresOnlyChangesMadeByTheSession() {
        var mode: Int32 = 0
        var writes: [Int32] = []
        let session = FunctionKeyModeSession(
            read: { mode },
            write: {
                mode = $0
                writes.append($0)
                return true
            })
        session.enable()
        session.enable()
        session.restore()
        #expect(mode == 0)
        #expect(writes == [1, 0])

        mode = 1
        session.enable()
        session.restore()
        #expect(writes == [1, 0])
    }

    @Test func preservesExternalChangesAndRetriesFailedRestore() {
        var mode: Int32 = 0
        var failWrite = false
        let session = FunctionKeyModeSession(
            read: { mode },
            write: {
                if failWrite { return false }
                mode = $0
                return true
            })
        session.enable()
        mode = 2
        session.restore()
        #expect(mode == 2)

        mode = 0
        session.enable()
        failWrite = true
        session.restore()
        #expect(mode == 1)
        failWrite = false
        session.restore()
        #expect(mode == 0)
    }

    @Test func retriesWhenReadingTheCurrentModeFails() {
        var mode: Int32 = 0
        var readAvailable = true
        let session = FunctionKeyModeSession(
            read: { readAvailable ? mode : nil },
            write: {
                mode = $0
                return true
            })
        session.enable()
        readAvailable = false
        #expect(!session.restore())
        #expect(mode == 1)
        readAvailable = true
        #expect(session.restore())
        #expect(mode == 0)
    }
}
