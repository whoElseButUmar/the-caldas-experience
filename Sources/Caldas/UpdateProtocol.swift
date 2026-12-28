import Foundation

@objc(CaldasUpdating) protocol CaldasUpdating {
    // Pass nil to check GitHub, or the version offered by a previous check to install it.
    func request(_ installVersion: String?, reply: @escaping (String?, String?) -> Void)
}
