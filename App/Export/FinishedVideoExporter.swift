import AVFoundation
import Photos
import CommentaryCore

enum ExportError: LocalizedError {
    case noVideo, cannotCreateSession, photosDenied
    var errorDescription: String? {
        switch self {
        case .noVideo: return "The recorded video could not be read."
        case .cannotCreateSession: return "The video could not be prepared for export."
        case .photosDenied: return "CommentaryV needs permission to save to Photos."
        }
    }
}

enum FinishedVideoExporter {
    /// Mixes court sound (0.6) and commentary (1.0) over clean.mov into finished.mp4.
    static func export(folder: GameFolder, progress: @escaping (Double) -> Void) async throws -> URL {
        let composition = AVMutableComposition()
        let asset = AVURLAsset(url: folder.cleanVideo)
        let duration = try await asset.load(.duration)
        let full = CMTimeRange(start: .zero, duration: duration)

        guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first,
              let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ExportError.noVideo }
        try video.insertTimeRange(full, of: sourceVideo, at: .zero)
        video.preferredTransform = try await sourceVideo.load(.preferredTransform)

        var params: [AVMutableAudioMixInputParameters] = []
        if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first,
           let court = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try court.insertTimeRange(full, of: sourceAudio, at: .zero)
            let p = AVMutableAudioMixInputParameters(track: court)
            p.setVolume(0.6, at: .zero)
            params.append(p)
        }
        if FileManager.default.fileExists(atPath: folder.commentaryAudio.path) {
            let commentary = AVURLAsset(url: folder.commentaryAudio)
            let cDuration = try await commentary.load(.duration)
            if cDuration.seconds > 0,
               let source = try await commentary.loadTracks(withMediaType: .audio).first,
               let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let length = CMTimeMinimum(cDuration, duration)   // never longer than the video
                try track.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: source, at: .zero)
                let p = AVMutableAudioMixInputParameters(track: track)
                p.setVolume(1.0, at: .zero)
                params.append(p)
            }
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = params

        let temp = folder.url.appendingPathComponent("finished.partial.mp4")
        try? FileManager.default.removeItem(at: temp)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHEVC1920x1080) else {
            throw ExportError.cannotCreateSession
        }
        session.audioMix = mix
        let watcher = Task {
            for await state in session.states(updateInterval: 0.25) {
                if case .exporting(let p) = state { progress(p.fractionCompleted) }
            }
        }
        defer { watcher.cancel() }
        try await session.export(to: temp, as: .mp4)
        try? FileManager.default.removeItem(at: folder.finishedVideo)
        try FileManager.default.moveItem(at: temp, to: folder.finishedVideo)   // only complete files get the real name
        progress(1)
        return folder.finishedVideo
    }

    static func saveToPhotos(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportError.photosDenied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}
