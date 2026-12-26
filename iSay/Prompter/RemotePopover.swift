import SwiftUI
import CoreImage.CIFilterBuiltins

struct RemotePopover: View {
    @Environment(PrompterController.self) private var prompter

    var body: some View {
        VStack(spacing: 14) {
            Text("Phone Remote").font(.monoHeadline)
            if let url = prompter.remoteURL {
                if let qr = QRCode.image(for: url.absoluteString) {
                    Image(nsImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 200, height: 200)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                }
                Text(prompter.remoteAllowed
                     ? "Scan with your phone’s camera.\nYour phone and Mac must be on the same Wi-Fi network."
                     : "Your phone can’t connect yet. Allow iSay in System Settings, under Privacy & Security ▸ Local Network.")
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
    static func image(for string: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
