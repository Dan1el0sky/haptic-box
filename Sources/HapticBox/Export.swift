import UIKit
import SwiftUI

struct ShareItem: Identifiable { let id = UUID(); let url: URL }

/// The standard iOS share sheet, so you can pick Claude, Files, AirDrop, etc.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct Segment: Codable {
    let label: String
    let style: String
    let param: Double      // taps/sec for clicks and buzz pulses, sharpness for steady buzz
    let start: Double      // seconds from the start of recording.wav
    let end: Double
    var rms: Float?        // loudness measured 0.25–0.65 s after start (calibration only)
    var pitchHz: Double?   // rough pitch estimate for that window
}

struct Report: Codable {
    let kind: String
    let song: String?
    let created: String
    let device: String
    let osVersion: String
    let sampleRate: Double
    let style: String
    let lo: Double
    let hi: Double
    let baselineRms: Float
    let explanation: String
    let segments: [Segment]
}

enum Exporter {
    /// Zips a folder using the system's own zip support.
    static func zip(folder: URL) throws -> URL {
        var coordError: NSError?
        var result: URL?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordError) { zipURL in
            let dest = folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + ".zip")
            try? FileManager.default.removeItem(at: dest)
            do { try FileManager.default.copyItem(at: zipURL, to: dest); result = dest } catch { copyError = error }
        }
        if let e = coordError ?? copyError { throw e }
        guard let r = result else { throw CocoaError(.fileWriteUnknown) }
        return r
    }
}
