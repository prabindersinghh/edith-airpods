import EdithCore
import SwiftUI
import UIKit
import Vision

/// "What's in front of me?" / "Read this sign." Opens the camera; EDITH reads any text with
/// on-device OCR, names what she sees, and, with a Claude key, describes the scene in full.
enum Look {
    static func analyse(_ image: UIImage, settings: AppSettings) async -> String {
        guard let cg = image.cgImage else { return "I couldn't read that photo." }
        let text = ocr(cg)
        let labels = classify(cg)
        if settings.hasAnthropicKey, !settings.usesAppleBrain,
           let jpeg = image.jpegData(compressionQuality: 0.6),
           let answer = try? await Brain.describeImage(jpeg, prompt: "Describe what is in front of me in two short spoken sentences. If there is text, read the important part.", settings: settings) {
            return answer
        }
        var parts: [String] = []
        if !labels.isEmpty { parts.append("I see " + labels.prefix(3).joined(separator: ", ") + ".") }
        if !text.isEmpty { parts.append("It says: " + TextTools.clip(text, to: 280)) }
        return parts.isEmpty ? "I can't make out anything clear. Try holding the phone steady." : parts.joined(separator: " ")
    }

    static func ocr(_ cg: CGImage) -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: cg).perform([req])
        return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    static func classify(_ cg: CGImage) -> [String] {
        let req = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([req])
        return (req.results ?? [])
            .filter { $0.confidence > 0.35 }
            .prefix(5)
            .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onImage) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage?) -> Void
        init(_ f: @escaping (UIImage?) -> Void) { onImage = f }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onImage(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onImage(nil) }
    }
}
