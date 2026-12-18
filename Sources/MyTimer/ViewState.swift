import SwiftUI

// The macOS 27 SDK declares `@State` as a macro whose plugin (SwiftUIMacros)
// ships only with Xcode, so `@State` fails to build with the standalone
// Command Line Tools. The underlying `State` property wrapper still exists;
// spelling it through a typealias uses the wrapper directly and builds with
// either toolchain.
typealias ViewState = SwiftUI.State
