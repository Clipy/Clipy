//
//  RecognizeTextRequest.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/12.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import DependenciesMacros
import Foundation
import Vision

@DependencyClient
struct RecognizeTextRequest: Sendable {
    var perform: @Sendable (_ imageData: Data) throws -> String
}

extension DependencyValues {
    var recognizeTextRequest: RecognizeTextRequest {
        get { self[RecognizeTextRequestKey.self] }
        set { self[RecognizeTextRequestKey.self] = newValue }
    }

    private enum RecognizeTextRequestKey: DependencyKey {
        static let liveValue = RecognizeTextRequest(
            perform: { imageData in
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.automaticallyDetectsLanguage = true
                let handler = VNImageRequestHandler(data: imageData)
                try handler.perform([request])
                return request.results?
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n") ?? ""
            }
        )

        static let testValue = RecognizeTextRequest()
    }
}
