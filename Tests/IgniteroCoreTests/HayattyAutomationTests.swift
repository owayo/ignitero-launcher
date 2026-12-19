import Carbon
import Foundation
import Synchronization
import Testing

@testable import IgniteroCore

@Suite("Hayatty の Apple Events")
struct HayattyAutomationTests {
  private static func reply(id: Int32) -> NSAppleEventDescriptor {
    let reply = NSAppleEventDescriptor(
      eventClass: kCoreEventClass, eventID: kAEAnswer, targetDescriptor: nil,
      returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
    )
    reply.setParam(NSAppleEventDescriptor(int32: id), forKeyword: keyDirectObject)
    return reply
  }

  @Test("Hayatty の選択した PID に、ホームから展開したフォルダを 1 つの引数として送る")
  func hayattyOpensWorkingFolder() async throws {
    let path = #"日本語 O'Neil "project"\docs"#
    let pid = ProcessInfo.processInfo.processIdentifier
    try await HayattyAutomation.openDirectory("~/\(path)").send(to: pid) { event in
      #expect(event.eventClass == NSHFSTypeCodeFromFileType("'Hyty'"))
      #expect(event.eventID == NSHFSTypeCodeFromFileType("'NewW'"))
      let address = event.attributeDescriptor(forKeyword: keyAddressAttr)
      #expect(address?.descriptorType == typeKernelProcessID)
      #expect(address?.data == NSAppleEventDescriptor(processIdentifier: pid).data)
      #expect(
        event.paramDescriptor(forKeyword: NSHFSTypeCodeFromFileType("'Wdir'"))?.stringValue
          == FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path).path)
      return Self.reply(id: 1)
    }
  }

  @Test("作成したワークスペースとタブの ID を使って同じ PID にコマンドを送る")
  func sendsCommandToCreatedTab() async throws {
    let pid = ProcessInfo.processInfo.processIdentifier
    let opened = NSHFSTypeCodeFromFileType("'NewW'")
    let currentTab = NSHFSTypeCodeFromFileType("'CurT'")
    let execute = NSHFSTypeCodeFromFileType("'Exec'")
    let received = Mutex<[UInt32]>([])
    try await HayattyAutomation.runCommand("pwd -P").send(to: pid) { event in
      received.withLock { $0.append(event.eventID) }
      #expect(
        event.attributeDescriptor(forKeyword: keyAddressAttr)?.data
          == NSAppleEventDescriptor(processIdentifier: pid).data)
      if event.eventID == opened { return Self.reply(id: 27) }
      #expect(
        event.paramDescriptor(forKeyword: NSHFSTypeCodeFromFileType("'Wsid'"))?.int32Value == 27)
      if event.eventID == execute {
        #expect(
          event.paramDescriptor(forKeyword: NSHFSTypeCodeFromFileType("'Tbid'"))?.int32Value == 9)
        #expect(event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue == "pwd -P")
      }
      return Self.reply(id: 9)
    }
    #expect(received.withLock { $0 } == [opened, currentTab, execute])
  }
}
