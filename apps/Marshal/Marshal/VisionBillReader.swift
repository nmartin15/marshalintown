import Foundation
import MarshalRecords
import UIKit
import Vision

enum VisionBillReader {
  static func tokens(from image: UIImage, pageIndex: Int) async throws -> [OcrToken] {
    guard let cgImage = image.cgImage else {
      throw ArchiveError("That page image could not be read.")
    }

    return try await withCheckedThrowingContinuation { continuation in
      let request = VNRecognizeTextRequest { request, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }
        let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
        var tokens: [OcrToken] = []
        for observation in observations {
          guard let candidate = observation.topCandidates(1).first else { continue }
          let box = observation.boundingBox
          // Vision uses bottom-left origin; Marshal stores top-left normalized boxes.
          let normalized = NormalizedBox(
            pageIndex: pageIndex,
            x: Double(box.origin.x),
            y: Double(1 - box.origin.y - box.size.height),
            width: Double(box.size.width),
            height: Double(box.size.height)
          )
          tokens.append(
            OcrToken(
              pageIndex: pageIndex,
              text: candidate.string,
              confidence: Double(candidate.confidence),
              box: normalized
            )
          )
        }
        continuation.resume(returning: tokens)
      }
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = false

      let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
      do {
        try handler.perform([request])
      } catch {
        continuation.resume(throwing: error)
      }
    }
  }
}
