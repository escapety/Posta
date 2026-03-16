import AppKit
import Foundation
import Vision

/// OCR 识别服务 - 使用 Apple Vision 框架识别图片中的文字
final class OCRService {
    static let shared = OCRService()

    private let queue = DispatchQueue(label: "com.mypaste.history.ocr", qos: .utility)

    private init() {}

    /// 对指定路径的图片进行 OCR 文字识别
    /// - Parameters:
    ///   - path: 图片文件路径
    ///   - completion: 识别完成回调，返回识别到的文字（可能为 nil）
    func recognizeText(imageAt path: String, completion: @escaping (String?) -> Void) {
        queue.async {
            guard let image = NSImage(contentsOfFile: path),
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else {
                completion(nil)
                return
            }

            let request = VNRecognizeTextRequest { request, error in
                guard error == nil,
                      let observations = request.results as? [VNRecognizedTextObservation]
                else {
                    completion(nil)
                    return
                }

                let text = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")

                completion(text.isEmpty ? nil : text)
            }

            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                completion(nil)
            }
        }
    }
}
