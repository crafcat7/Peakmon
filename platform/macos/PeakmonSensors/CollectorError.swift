import Darwin

/// Errors emitted by the collectors in this module.
enum CollectorError: Error, Sendable {
    case machCallFailed(kern_return_t)
    case sysctlFailed(Int32)
}
