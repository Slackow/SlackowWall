import CoreGraphics
import Testing

@testable import SlackowWall

struct MinecraftMouseFixesTests {
    @Test func controlClickPreservesOtherModifiers() throws {
        let event = try #require(CGEvent(source: nil))
        event.flags = [.maskControl, .maskShift]
        MinecraftMouseFixes.apply(to: event, type: .leftMouseDown, controlClick: true, shiftScroll: true)
        #expect(!event.flags.contains(.maskControl))
        #expect(event.flags.contains(.maskShift))
    }

    @Test func shiftScrollAndDisabledFixes() throws {
        let event = try #require(CGEvent(source: nil))
        event.flags = [.maskControl, .maskShift]
        MinecraftMouseFixes.apply(to: event, type: .scrollWheel, controlClick: true, shiftScroll: true)
        #expect(event.flags.contains(.maskControl))
        #expect(!event.flags.contains(.maskShift))

        event.flags = [.maskControl, .maskShift]
        MinecraftMouseFixes.apply(to: event, type: .leftMouseUp, controlClick: false, shiftScroll: false)
        #expect(event.flags.contains(.maskControl))
        #expect(event.flags.contains(.maskShift))
    }
}
