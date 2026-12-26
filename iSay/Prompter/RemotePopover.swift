import SwiftUI
import CoreImage.CIFilterBuiltins

struct RemotePopover: View {
    @Environment(PrompterController.self) private var prompter

    var body: some View {
        VStack(spacing: 14) {
            Text("Phone Remote").font(.monoHeadline)
            if let url = prompter.remoteURL {
                if let qr = QRCode.image(for: url.absoluteString) {
                    Image(decorative: qr, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 200, height: 200)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                }
                Text(prompter.remoteAllowed
                     ? "Scan with your phone’s camera.\nYour phone and \(Device.name) must be on the same Wi-Fi network."
                     : "Your phone can’t connect yet. Allow iSay in \(Device.settings), under Privacy & Security ▸ Local Network.")
                    .font(.monoCallout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(prompter.remoteAllowed ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(url.absoluteString)
                    .font(.monoCaption)
                    .textSelection(.enabled)
                    .foregroundStyle(.tertiary)
            } else if let error = prompter.remoteError {
                Label(error, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.secondary)
                    .frame(width: 240)
                Button("Try Again") { prompter.startRemote() }
            } else {
                ProgressView().frame(width: 224, height: 224)
            }
        }
        .frame(width: 280)
        .padding(22)
    }
}

enum QRCode {
    static func image(for string: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
