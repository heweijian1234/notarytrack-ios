import Foundation
import Darwin

// MARK: - 崩溃黑匣子（2026-11-30 健哥令：崩溃三轮未清，装黑匣子拿真实堆栈终结猜谜）
// 捕获：NSException（SwiftUI/Foundation 崩溃主形态）+ 致命信号（EXC_BAD_ACCESS 等）
// 落盘：UserDefaults（轻量，App 重启即读）——下次启动「我的」页显示报告，一键复制
// 依据：https://developer.apple.com/forums/thread/852844 类 SwiftUI 崩溃多为 NSInternalInconsistencyException

/// C 兼容的信号→说明表（handler 内不能调 Swift 函数，先建好查表）
private let crashSignalNotes: [Int32: String] = [
    SIGABRT: "SIGABRT abort (assertion/uncaught exception)",
    SIGSEGV: "SIGSEGV bad memory access",
    SIGBUS:  "SIGBUS bus error",
    SIGILL:  "SIGILL illegal instruction",
    SIGFPE:  "SIGFPE arithmetic error",
    SIGTRAP: "SIGTRAP breakpoint trap",
]

/// 落盘统一入口：已有 NSException 报告就不覆盖。
/// 🔴七轮修复（11-30 实锤）：ObjC 异常路径是「NSSetUncaughtExceptionHandler 先落盘 → abort → SIGABRT
/// → 信号 handler 再落盘」——信号版把带 reason 的异常版覆盖了，最值钱的一行（reason）丢失。
private func crashSave(_ report: String, isException: Bool) {
    let key = CrashReporter.reportKey
    if !isException, UserDefaults.standard.string(forKey: key)?.contains("[type] NSException") == true {
        return   // 已有异常报告（带 reason），信号版不覆盖
    }
    UserDefaults.standard.set(report, forKey: key)
}

/// C 兼容 handler（只触碰闭包捕获的不可变值，无 Swift 运行时调用）
private func crashSignalHandler(_ s: Int32) -> Void {
    let note = crashSignalNotes[s] ?? "signal \(s)"
    let report = """
    [crash time] \(Date())
    [type] Signal \(s)
    [note] \(note)
    [stack]
    \(Thread.callStackSymbols.prefix(25).joined(separator: "\n"))
    """
    crashSave(report, isException: false)
    signal(s, SIG_DFL)
    raise(s)
}

enum CrashReporter {
    static let reportKey = "notarytrack.lastCrashReport"
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true

        // 1. NSException 捕获（SwiftUI 布局/导航类崩溃主形态）
        NSSetUncaughtExceptionHandler { exception in
            let report = """
            [crash time] \(Date())
            [type] NSException
            [name] \(exception.name.rawValue)
            [reason] \(exception.reason ?? "none")
            [stack]
            \(exception.callStackSymbols.prefix(25).joined(separator: "\n"))
            """
            crashSave(report, isException: true)
        }

        // 2. 致命信号捕获（内存访问类崩溃）
        for sig in crashSignalNotes.keys {
            signal(sig, crashSignalHandler)
        }
    }

    static var lastReport: String? {
        let r = UserDefaults.standard.string(forKey: reportKey)
        if r != nil { UserDefaults.standard.removeObject(forKey: reportKey) }  // 读即清（只报一次）
        return r
    }
}
