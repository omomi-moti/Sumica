import SwiftUI

/// 記録を開けなかったとき。空の部屋から始めると元の記録を上書きしてしまうので、ここで止める
struct OpenFailedView: View {
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(Copy.openFailed, systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text(Copy.openFailedNote)
        } actions: {
            Button(Copy.openAgain, action: retry).buttonStyle(.borderedProminent).tint(Palette.teal.color).controlSize(.large)
        }
    }
}
