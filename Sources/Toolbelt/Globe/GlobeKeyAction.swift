import Foundation

enum GlobeKeyAction {
    static let doNothing = 0

    private typealias Getter = @convention(c) () -> Int
    private typealias Setter = @convention(c) (Int) -> Void
    private static let library = dlopen("/System/Library/Frameworks/Carbon.framework/Carbon", RTLD_LAZY)

    static func get() -> Int? {
        guard let symbol = dlsym(library, "TISGetFnUsageType") else { return nil }
        return unsafeBitCast(symbol, to: Getter.self)()
    }

    static func set(_ value: Int) -> Bool {
        guard let symbol = dlsym(library, "TISUpdateFnUsageType") else { return false }
        unsafeBitCast(symbol, to: Setter.self)(value)
        return get() == value
    }
}
