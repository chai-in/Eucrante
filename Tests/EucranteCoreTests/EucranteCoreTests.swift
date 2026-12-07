@preconcurrency import AVFoundation
import XCTest

@testable import EucranteCore

final class EucranteCoreTests: XCTestCase {
  func testPresetDecisionAndJobStateLabelsCoverEveryPublicCase() throws {
    let presetNames: [EucrantePreset: String] = [
      .appleMusicBest: "Music — Best",
      .appleMusicEfficient: "Music — Efficient",
      .appleVideoBest: "Video — Best",
      .appleVideoEfficient: "Video — Efficient",
      .custom: "Custom",
    ]
    for preset in EucrantePreset.allCases {
      XCTAssertEqual(preset.displayName, presetNames[preset])
      XCTAssertEqual(preset.id, preset)
      XCTAssertEqual(
        preset.isAudio,
        preset == .appleMusicBest || preset == .appleMusicEfficient
      )
      XCTAssertEqual(preset.requiresLocalVerification, preset != .custom)
    }

    let decisions: [MediaDecision: String] = [
      .passthrough: "Preserved original",
      .remux: "Remuxed without quality loss",
      .transcodeAAC: "Converted to AAC",
      .transcodeALAC: "Converted to Apple Lossless",
      .transcodeHEVC: "Converted to HEVC",
    ]
    for decision in MediaDecision.allCases {
      XCTAssertEqual(decision.displayName, decisions[decision])
    }

    let stateNames: [PersistentJob.State: String] = [
      .queued: "Queued",
      .resolving: "Preparing",
      .awaitingSelection: "Choose an item",
      .downloading: "Downloading",
      .processing: "Optimizing for Apple devices",
      .verifying: "Checking the finished file",
      .uploading: "Finishing",
      .cancelling: "Cancelling",
      .completed: "Completed",
      .failed: "Failed",
      .cancelled: "Cancelled",
    ]
    for state in PersistentJob.State.allCases {
      XCTAssertEqual(state.displayName, stateNames[state])
      XCTAssertEqual(
        state.isActive,
        [.queued, .resolving, .downloading, .processing, .verifying, .uploading, .cancelling]
          .contains(
            state)
      )
    }

    let job = PersistentJob(
      sourceURL: try XCTUnwrap(URL(string: "https://media.example/song")),
      preset: .appleMusicBest
    )
    XCTAssertEqual(job.sourceHost, "media.example")
    XCTAssertNil(job.outputURL)
  }

  func testJobStoreRoundTripsRichMusicMetadataAndDecodesLegacyJobs() throws {
    let metadata = MediaMetadata(
      title: "Bkab (Speechless Mix)",
      artist: "Ethan Stoller",
      album: "Bkab (Speechless Mix)",
      albumArtist: "Ethan Stoller",
      year: 2008,
      sourceID: "OANZ_nJyMtA",
      sourceURL: URL(string: "https://www.youtube.com/watch?v=OANZ_nJyMtA"),
      artworkURL: URL(string: "https://i.ytimg.com/vi/OANZ_nJyMtA/maxresdefault.jpg")
    )
    let job = PersistentJob(
      sourceURL: URL(string: "https://www.youtube.com/watch?v=OANZ_nJyMtA")!,
      preset: .appleMusicBest,
      mediaMetadata: metadata,
      metadataOverrides: MediaMetadata(title: "My title")
    )
    let restored = try JSONDecoder().decode(
      PersistentJob.self,
      from: JSONEncoder().encode(job)
    )
    XCTAssertEqual(restored.mediaMetadata, metadata)
    XCTAssertEqual(restored.metadataOverrides?.title, "My title")
    XCTAssertTrue(restored.mediaMetadata?.hasMusicDetails == true)

    let legacy = Data(
      #"{"id":"938F37DB-5F94-4BD9-887C-523E933EA744","sourceURL":"https:\/\/example.com","preset":"apple-music-best","state":"completed","importedToMusic":true,"createdAt":"2026-08-19T18:01:27Z","updatedAt":"2026-08-19T18:01:46Z"}"#
        .utf8
    )
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    XCTAssertNil(try decoder.decode(PersistentJob.self, from: legacy).mediaMetadata)
    XCTAssertNil(try decoder.decode(PersistentJob.self, from: legacy).metadataOverrides)
  }

  func testManualMusicMetadataOverridesProviderFieldsAndPreservesSourceDetails() {
    let provider = MediaMetadata(
      title: "Provider Title",
      artist: "Provider Artist",
      album: "Provider Album",
      genre: "Electronic",
      year: 2020,
      description: "Provider description",
      sourceID: "provider-id",
      sourceURL: URL(string: "https://example.com/watch"),
      artworkURL: URL(string: "https://example.com/thumbnail.webp")
    )
    let overrides = MediaMetadata(
      title: "  My Title  ",
      artist: "My Artist",
      year: 2026,
      trackNumber: 3,
      artworkURL: URL(fileURLWithPath: "/tmp/manual-cover.jpg")
    )

    let merged = provider.applyingUserOverrides(overrides)

    XCTAssertEqual(merged.title, "My Title")
    XCTAssertEqual(merged.artist, "My Artist")
    XCTAssertEqual(merged.album, "Provider Album")
    XCTAssertEqual(merged.genre, "Electronic")
    XCTAssertEqual(merged.year, 2026)
    XCTAssertEqual(merged.trackNumber, 3)
    XCTAssertEqual(merged.sourceID, "provider-id")
    XCTAssertEqual(merged.description, "Provider description")
    XCTAssertEqual(merged.artworkURL?.path, "/tmp/manual-cover.jpg")
  }

  func testSourceURLValidation() throws {
    let url = try SourceURLValidator.validate("  https://example.com/watch?v=1  ")
    XCTAssertEqual(url.host, "example.com")
    XCTAssertThrowsError(try SourceURLValidator.validate(""))
    XCTAssertThrowsError(try SourceURLValidator.validate("file:///tmp/video.mp4"))
    XCTAssertThrowsError(try SourceURLValidator.validate("example.com/video"))
    XCTAssertThrowsError(try SourceURLValidator.validate("https://user:secret@example.com/video"))
    XCTAssertThrowsError(try SourceURLValidator.validate(String(repeating: "a", count: 8_193)))
    XCTAssertEqual(
      SourceURLValidationError.empty.errorDescription, "Paste a public media link first.")
    XCTAssertEqual(
      SourceURLValidationError.invalid.errorDescription, "Enter a complete HTTP or HTTPS link.")
    XCTAssertEqual(
      SourceURLValidationError.tooLong.errorDescription, "This link is too long to process safely.")
  }

  func testPersistenceErrorDescriptionsAndInvalidBookmarkData() throws {
    XCTAssertThrowsError(try OutputFolderBookmark.resolve(Data()))
    XCTAssertEqual(
      OutputFolderError.create("details").errorDescription,
      "Eucrante could not remember the selected output folder."
    )
    XCTAssertEqual(
      OutputFolderError.resolve("details").errorDescription,
      "The selected output folder is no longer available. Choose it again."
    )
    XCTAssertEqual(
      SecureCredentialFileError.invalidFilename.errorDescription,
      "The temporary credential filename was invalid."
    )
    XCTAssertEqual(
      SecureCredentialFileError.create.errorDescription,
      "Eucrante could not create its protected temporary credential file."
    )
    XCTAssertEqual(
      SecureCredentialFileError.fileSystem("details").errorDescription,
      "Eucrante could not protect its temporary credential file."
    )
  }

  func testSecureCredentialWriteReplacesExistingFileAndRejectsFileAsDirectory() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "EucranteCredentialBranches-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let first = try SecureCredentialFile.write(Data("first".utf8), named: "secret", to: root)
    let second = try SecureCredentialFile.write(Data("second".utf8), named: "secret", to: root)
    XCTAssertEqual(first, second)
    XCTAssertEqual(try Data(contentsOf: second), Data("second".utf8))

    let blockingFile = root.appendingPathComponent("not-a-directory")
    try Data("file".utf8).write(to: blockingFile)
    XCTAssertThrowsError(
      try SecureCredentialFile.write(Data("x".utf8), named: "secret", to: blockingFile)
    )
  }

  func testFilenameSanitizerRemovesTraversalAndControlCharacters() {
    let sanitized = FilenameSanitizer.sanitize("../../bad:name/video.mp4")
    XCTAssertFalse(sanitized.contains("/"))
    XCTAssertFalse(sanitized.contains("\\"))
    XCTAssertFalse(sanitized.contains(":"))
    XCTAssertEqual(FilenameSanitizer.sanitize("\u{0000}\n"), "download")
    XCTAssertLessThanOrEqual(
      FilenameSanitizer.sanitize(String(repeating: "a", count: 300) + ".mp4").count, 180)
  }

  func testEveryFilenameStyleHasAUsefulPreview() {
    for style in FilenameStyle.allCases {
      XCTAssertFalse(style.displayName.isEmpty)
      XCTAssertFalse(style.sampleFilename.isEmpty)
      XCTAssertTrue(style.sampleFilename.hasSuffix(".mp4"))
    }
    XCTAssertEqual(FilenameStyle.basic.sampleFilename, "Midnight Drive.mp4")
    XCTAssertNotEqual(FilenameStyle.classic.sampleFilename, FilenameStyle.pretty.sampleFilename)
  }

  func testFilenameStylesDriveTheSavedFilename() {
    XCTAssertEqual(
      FilenameStyle.classic.filename(
        title: "Midnight Drive", creator: "Aurora Vale", sourceID: "dQ8k2Lm7",
        pathExtension: "mp4"),
      "Midnight Drive - Aurora Vale.mp4"
    )
    XCTAssertEqual(
      FilenameStyle.pretty.filename(
        title: "Midnight Drive", creator: "Aurora Vale", sourceID: "dQ8k2Lm7",
        pathExtension: "mp4"),
      "Midnight Drive • Aurora Vale.mp4"
    )
    XCTAssertEqual(
      FilenameStyle.basic.filename(
        title: "Midnight Drive", creator: "Aurora Vale", sourceID: "dQ8k2Lm7",
        pathExtension: "mp4"),
      "Midnight Drive.mp4"
    )
    XCTAssertEqual(
      FilenameStyle.nerdy.filename(
        title: "Midnight Drive", creator: "Aurora Vale", sourceID: "dQ8k2Lm7",
        pathExtension: "mp4"),
      "Midnight Drive [dQ8k2Lm7].mp4"
    )
    XCTAssertEqual(
      FilenameStyle.classic.filename(
        title: "Midnight Drive", creator: nil, sourceID: nil, pathExtension: "m4a"),
      "Midnight Drive.m4a"
    )
  }

  func testOneClickPresetsOverrideCustomPreferences() {
    var custom = DownloadPreferences()
    custom.downloadMode = .mute
    custom.videoQuality = .p360

    let music = EucrantePreset.appleMusicEfficient.requestPreferences(from: custom)
    XCTAssertEqual(music.downloadMode, .audio)
    XCTAssertEqual(music.videoQuality, .maximum)

    let video = EucrantePreset.appleVideoBest.requestPreferences(from: custom)
    XCTAssertEqual(video.downloadMode, .automatic)
    XCTAssertEqual(video.videoQuality, .maximum)
  }

  func testVideoSelectorPreservesH264FastPathThrough1080p() {
    let selector = LocalMediaAcquirer.videoFormatSelector(videoQuality: .p1080)
    XCTAssertTrue(selector.hasPrefix("bestvideo[vcodec^=avc1]"))
    XCTAssertFalse(selector.contains("vp9"))
    XCTAssertTrue(selector.contains("height<=1080"))
  }

  func testVideoSelectorPrefersVP9For1440pAndAbove() {
    for quality in [VideoQuality.p1440, .p2160, .p4320, .maximum] {
      let selector = LocalMediaAcquirer.videoFormatSelector(videoQuality: quality)
      XCTAssertTrue(selector.hasPrefix("bestvideo[vcodec^=vp9]"))
      XCTAssertTrue(selector.contains("bestvideo[vcodec^=avc1]"))
    }
    XCTAssertTrue(
      LocalMediaAcquirer.videoFormatSelector(videoQuality: .p2160).contains("height<=2160"))
  }

  func testWideVideoConversionUsesAppleHardwareHEVCWithoutGPLCodec() {
    let arguments = AppleVideoTranscoder.arguments(
      video: URL(fileURLWithPath: "/tmp/source.webm"),
      audio: URL(fileURLWithPath: "/tmp/audio.m4a"),
      output: URL(fileURLWithPath: "/tmp/output.mp4"),
      quality: .best
    )
    XCTAssertTrue(arguments.contains("hevc_videotoolbox"))
    XCTAssertTrue(arguments.contains("hvc1"))
    XCTAssertTrue(arguments.contains("copy"))
    XCTAssertEqual(arguments[arguments.firstIndex(of: "-allow_sw")! + 1], "1")
    XCTAssertFalse(arguments.contains("libx265"))
    XCTAssertEqual(arguments.last, "/tmp/output.mp4")
  }

  func testWideVideoConversionProgressParsing() {
    let parsed = AppleVideoTranscoder.parseProgressTime("out_time_us=1250000")
    XCTAssertNotNil(parsed)
    XCTAssertEqual(parsed ?? 0, 1.25, accuracy: 0.0001)
    XCTAssertNil(AppleVideoTranscoder.parseProgressTime("progress=continue"))
    XCTAssertEqual(AppleVideoTranscoder.parseProgressTime("out_time_ms=2500000") ?? 0, 2.5)
    XCTAssertNil(AppleVideoTranscoder.parseProgressTime("out_time_us=invalid"))
    XCTAssertNil(AppleVideoTranscoder.parseProgressTime("out_time_ms=invalid"))
  }

  func testAppleVideoTranscoderSuccessFailureAndMissingOutput() async throws {
    let root = temporaryDirectory("EucranteTranscoderTests")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let video = root.appendingPathComponent("video.webm")
    let audio = root.appendingPathComponent("audio.m4a")
    try Data("video".utf8).write(to: video)
    try Data("audio".utf8).write(to: audio)
    let success = try executableScript(
      """
      #!/bin/sh
      for last do :; done
      printf 'out_time_us=500000\n'
      printf 'out_time_ms=1500000\n'
      printf 'done' > "$last"
      """,
      named: "success-ffmpeg",
      in: root
    )
    let progress = LockedProgressRecorder()
    let output = try await AppleVideoTranscoder(executable: success).transcode(
      video: video,
      audio: audio,
      duration: 2,
      quality: .efficient,
      workingDirectory: root.appendingPathComponent("success", isDirectory: true),
      progress: { progress.append($0) }
    )
    XCTAssertEqual(try Data(contentsOf: output), Data("done".utf8))
    XCTAssertEqual(progress.values.first, 0)
    XCTAssertEqual(progress.values.last, 1)
    XCTAssertTrue(progress.values.contains { abs($0 - 0.25) < 0.001 })
    XCTAssertTrue(progress.values.contains { abs($0 - 0.75) < 0.001 })

    let failure = try executableScript(
      "#!/bin/sh\nprintf 'provider diagnostic\\n'\nexit 7\n",
      named: "failed-ffmpeg",
      in: root
    )
    do {
      _ = try await AppleVideoTranscoder(executable: failure).transcode(
        video: video,
        audio: nil,
        duration: nil,
        quality: .best,
        workingDirectory: root.appendingPathComponent("failure", isDirectory: true)
      )
      XCTFail("Expected converter failure")
    } catch let error as AppleVideoTranscodeError {
      XCTAssertEqual(error, .failed("provider diagnostic"))
    }

    let noOutput = try executableScript(
      "#!/bin/sh\nexit 0\n",
      named: "empty-ffmpeg",
      in: root
    )
    await xctAssertThrowsErrorAsync(
      try await AppleVideoTranscoder(executable: noOutput).transcode(
        video: video,
        audio: nil,
        duration: nil,
        quality: .best,
        workingDirectory: root.appendingPathComponent("empty", isDirectory: true)
      )
    ) { error in
      XCTAssertEqual(error as? AppleVideoTranscodeError, .outputMissing)
    }

    await xctAssertThrowsErrorAsync(
      try await AppleVideoTranscoder(
        executable: root.appendingPathComponent("missing-ffmpeg")
      ).transcode(
        video: video,
        audio: nil,
        duration: nil,
        quality: .best,
        workingDirectory: root.appendingPathComponent("missing", isDirectory: true)
      )
    ) { error in
      XCTAssertEqual(error as? AppleVideoTranscodeError, .toolMissing)
    }
  }

  func testLocalAcquirerRunsAudioMergeMuteAndTranscodeBranches() async throws {
    let root = temporaryDirectory("EucranteAcquirerTests")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let appleScript = try downloaderScript(codec: "avc1", in: root, name: "apple-downloader")
    let wideScript = try downloaderScript(codec: "vp9", in: root, name: "wide-downloader")
    let source = try XCTUnwrap(URL(string: "https://example.com/watch?id=fixture"))
    let cookie = root.appendingPathComponent("cookies.txt")
    try Data("cookie".utf8).write(to: cookie)

    let audioProgress = LockedProgressRecorder()
    let audioResult = try await acquirer(downloader: appleScript).acquire(
      sourceURL: source,
      preset: .appleMusicEfficient,
      preferences: DownloadPreferences(filenameStyle: .pretty),
      cookieFile: cookie,
      workingDirectory: root.appendingPathComponent("audio-job", isDirectory: true),
      progress: { audioProgress.append($0.fraction ?? -1) }
    )
    guard case .single(let audioURL, let audioName, let audioMetadata) = audioResult else {
      return XCTFail("Expected audio result")
    }
    XCTAssertEqual(audioURL.pathExtension, "m4a")
    XCTAssertEqual(audioName, "Track Name • Test Artist.m4a")
    XCTAssertEqual(audioMetadata.album, "Test Album")
    XCTAssertEqual(audioMetadata.albumArtist, "Album Artist")
    XCTAssertEqual(audioMetadata.composer, "Composer")
    XCTAssertEqual(audioMetadata.genre, "Electronic")
    XCTAssertEqual(audioMetadata.year, 2024)
    XCTAssertEqual(audioMetadata.trackNumber, 2)
    XCTAssertEqual(audioMetadata.trackCount, 9)
    XCTAssertEqual(audioMetadata.discNumber, 1)
    XCTAssertEqual(audioMetadata.discCount, 2)
    XCTAssertEqual(audioMetadata.sourceID, "fixture-id")
    XCTAssertEqual(audioMetadata.artworkURL?.absoluteString, "https://example.com/cover.webp")
    XCTAssertTrue(audioProgress.values.contains(0.5))
    XCTAssertTrue(audioProgress.values.contains(1))

    let mergeResult = try await acquirer(downloader: appleScript).acquire(
      sourceURL: source,
      preset: .appleVideoBest,
      preferences: DownloadPreferences(filenameStyle: .basic),
      cookieFile: nil,
      workingDirectory: root.appendingPathComponent("merge-job", isDirectory: true),
      progress: { _ in }
    )
    guard case .merge(let video, let audio, let name, _) = mergeResult else {
      return XCTFail("Expected merge result")
    }
    XCTAssertEqual(video.lastPathComponent, "media-01.mp4")
    XCTAssertEqual(audio.lastPathComponent, "media-02.m4a")
    XCTAssertEqual(name, "Track Name.mp4")
    XCTAssertEqual(
      try String(
        contentsOf: root.appendingPathComponent("merge-job/.invocations"), encoding: .utf8),
      "call\n")

    var mutePreferences = DownloadPreferences()
    mutePreferences.downloadMode = .mute
    let muteResult = try await acquirer(downloader: appleScript).acquire(
      sourceURL: source,
      preset: .custom,
      preferences: mutePreferences,
      cookieFile: nil,
      workingDirectory: root.appendingPathComponent("mute-job", isDirectory: true),
      progress: { _ in }
    )
    guard case .single(let muteURL, _, _) = muteResult else {
      return XCTFail("Expected mute passthrough")
    }
    XCTAssertEqual(muteURL.lastPathComponent, "media-01.mp4")

    let transcodeResult = try await acquirer(downloader: wideScript).acquire(
      sourceURL: source,
      preset: .appleVideoEfficient,
      preferences: DownloadPreferences(filenameStyle: .nerdy),
      cookieFile: nil,
      workingDirectory: root.appendingPathComponent("transcode-job", isDirectory: true),
      progress: { _ in }
    )
    guard
      case .transcode(let wideVideo, let wideAudio, let wideName, let duration, let quality, _) =
        transcodeResult
    else { return XCTFail("Expected HEVC transcode") }
    XCTAssertEqual(wideVideo.lastPathComponent, "media-01.mp4")
    XCTAssertEqual(wideAudio?.lastPathComponent, "media-02.m4a")
    XCTAssertEqual(wideName, "Track Name [fixture-id].mp4")
    XCTAssertEqual(duration, 123.5)
    XCTAssertEqual(quality, .efficient)

    let muteTranscode = try await acquirer(downloader: wideScript).acquire(
      sourceURL: source,
      preset: .custom,
      preferences: mutePreferences,
      cookieFile: nil,
      workingDirectory: root.appendingPathComponent("mute-transcode-job", isDirectory: true),
      progress: { _ in }
    )
    guard case .transcode(_, let absentAudio, _, _, let bestQuality, _) = muteTranscode else {
      return XCTFail("Expected mute HEVC transcode")
    }
    XCTAssertNil(absentAudio)
    XCTAssertEqual(bestQuality, .best)
  }

  func testSocialVideoFallbackUsesSingleCombinedFile() async throws {
    let root = temporaryDirectory("EucranteCombinedTests")
    defer { try? FileManager.default.removeItem(at: root) }
    let downloader = try executableScript(
      """
      #!/bin/sh
      selector=''
      output=''
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --format) selector="$2"; shift 2 ;;
          --output) output="$2"; shift 2 ;;
          *) shift ;;
        esac
      done
      case "$selector" in
        *',('* | *'acodec!=none'* | *'vcodec!=none'* ) printf '%s\n' 'ERROR: Requested format is not available'; exit 1 ;;
      esac
      file=$(printf '%s' "$output" | sed 's/%(autonumber)02d/01/;s/%(ext)s/mp4/')
      printf 'fixture-media' > "$file"
      printf '%s\n' 'EUCRANTE_BEGIN:1' 'EUCRANTE_TITLE:"Social Video"' 'EUCRANTE_VCODEC:"avc1"' 'EUCRANTE_END:1'
      """, named: "combined-downloader", in: root)
    let result = try await acquirer(downloader: downloader).acquire(
      sourceURL: URL(string: "https://instagram.com/reel/fixture")!, preset: .appleVideoBest,
      preferences: DownloadPreferences(), cookieFile: nil,
      workingDirectory: root.appendingPathComponent("job"), progress: { _ in })
    guard case .single(let url, let filename, _) = result else {
      return XCTFail("Expected a combined MP4")
    }
    XCTAssertEqual(url.pathExtension, "mp4")
    XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "combined")
    XCTAssertEqual(filename, "Social Video.mp4")
  }

  func testPartialTrackSelectionReusesCombinedMediaAndRecoversMissingTrack() async throws {
    let root = temporaryDirectory("EucrantePartialSelectionTests")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let video = root.appendingPathComponent("video.mp4")
    let tone = root.appendingPathComponent("tone.wav")
    try await makeVideo(at: video, duration: 1)
    try makeTone(at: tone)
    let processor = LocalMediaProcessor()
    let audio = try await processor.process(
      tone, preset: .appleMusicEfficient,
      suggestedFilename: "audio.m4a", destination: root)
    let combined = try await processor.merge(
      video: video, audio: audio.url, filename: "combined.mp4", workingDirectory: root)

    for (index, input) in [combined, video, audio.url].enumerated() {
      let downloader = try executableScript(
        """
        #!/bin/sh
        selector=''
        output=''
        while [ "$#" -gt 0 ]; do
          case "$1" in
            --format) selector="$2"; shift 2 ;;
            --output) output="$2"; shift 2 ;;
            *) shift ;;
          esac
        done
        file=$(printf '%s' "$output" | sed 's/%(autonumber)02d/01/;s/%(ext)s/mp4/')
        case "$selector" in
          *',('*) cp '\(input.path)' "$file" ;;
          *) cp '\(combined.path)' "$file" ;;
        esac
        printf '%s\\n' 'EUCRANTE_BEGIN:1' 'EUCRANTE_TITLE:"Partial selection"' 'EUCRANTE_END:1'
        """, named: "partial-downloader-\(index)", in: root)
      let working = root.appendingPathComponent("job-\(index)")
      let result = try await acquirer(downloader: downloader).acquire(
        sourceURL: URL(string: "https://example.com/video")!, preset: .appleVideoBest,
        preferences: DownloadPreferences(), cookieFile: nil,
        workingDirectory: working, progress: { _ in })
      guard case .single(let url, _, _) = result else {
        return XCTFail("Expected a verified combined file")
      }
      let expected = index == 0 ? working : working.appendingPathComponent("combined")
      XCTAssertEqual(
        url.deletingLastPathComponent().resolvingSymlinksInPath().path,
        expected.resolvingSymlinksInPath().path)
      let media = try await processor.inspect(url)
      XCTAssertNotNil(media.videoCodec)
      XCTAssertNotNil(media.audioCodec)
    }
  }

  func testBatchPreviewDeliversEachRequestedItemOnceAndRechecksMissingItems() async throws {
    actor Results {
      var events: [URL: [Result<MediaPreview, LocalAcquisitionError>]] = [:]
      func append(_ source: URL, _ result: Result<MediaPreview, LocalAcquisitionError>) {
        events[source, default: []].append(result)
      }
    }
    let root = temporaryDirectory("EucranteBatchPreview")
    defer { try? FileManager.default.removeItem(at: root) }
    let first = URL(string: "https://example.com/one")!
    let missing = URL(string: "https://example.com/two")!
    let login = URL(string: "https://www.youtube.com/watch?v=test")!
    let document = #"{"metadata":{"title":"Batch title"},"formats":[]}"#
    let cookie = try SecureCredentialFile.write(Data("fixture".utf8), named: "cookies", to: root)
    let helper = try executableScript(
      """
      #!/bin/sh
      batch=no
      has_cookie=no
      for arg do
        [ "$arg" = "--ignore-errors" ] && batch=yes
        [ "$arg" = '\(cookie.path)' ] && has_cookie=yes
      done
      [ "$has_cookie" = yes ] || exit 1
      if [ "$batch" = yes ]; then
        echo '{"source":"\(first.absoluteString)","document":\(document)}'
        echo '{"source":"\(first.absoluteString)","document":\(document)}'
        echo '{"source":"https://example.com/unrequested","document":\(document)}'
        echo 'ERROR: [youtube] test: Sign in to confirm your age' >&2
        exit 1
      fi
      [ "$arg" = '\(missing.absoluteString)' ] || exit 1
      echo '{"metadata":{"title":"Individual result"},"formats":[]}'
      """, named: "preview", in: root)
    let results = Results()
    try await acquirer(downloader: helper).previews(
      sourceURLs: [first, missing, login], cookieFile: cookie,
      workingDirectory: root.appendingPathComponent("probe")
    ) { source, result in await results.append(source, result) }
    let events = await results.events
    XCTAssertEqual(Set(events.keys), [first, missing, login])
    XCTAssertTrue(events.values.allSatisfy { $0.count == 1 })
    XCTAssertEqual(try events[first]?.first?.get().metadata.title, "Batch title")
    XCTAssertEqual(try events[missing]?.first?.get().metadata.title, "Individual result")
    XCTAssertEqual(events[login]?.first, .failure(.authenticationRequired))
  }

  func testLocalAcquirerBuildsPreviewFromDownloaderJSON() async throws {
    let root = temporaryDirectory("EucrantePreviewProbeTests")
    defer { try? FileManager.default.removeItem(at: root) }
    let json =
      #"{"metadata":{"id":"fixture-id","title":"Preview Title","uploader":"Creator","album":"Album","upload_date":"20250102","thumbnail":"https://example.com/cover.jpg","duration":125.5},"formats":[{"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a.40.2","abr":129.2,"filesize":2030000},{"format_id":"315","ext":"webm","vcodec":"vp9","acodec":"none","width":3840,"height":2160,"fps":60,"tbr":13000,"filesize_approx":203000000}]}"#
    let downloader = try executableScript(
      "#!/bin/sh\nprintf '%s\\n' '\(json)'\n",
      named: "preview-downloader",
      in: root
    )
    let source = try XCTUnwrap(URL(string: "https://example.com/watch?v=fixture"))
    let preview = try await acquirer(downloader: downloader).preview(
      sourceURL: source,
      cookieFile: nil,
      workingDirectory: root.appendingPathComponent("probe", isDirectory: true)
    )
    XCTAssertEqual(preview.metadata.title, "Preview Title")
    XCTAssertEqual(preview.metadata.artist, "Creator")
    XCTAssertEqual(preview.metadata.album, "Album")
    XCTAssertEqual(preview.metadata.year, 2025)
    XCTAssertEqual(preview.metadata.sourceID, "fixture-id")
    XCTAssertEqual(preview.metadata.sourceURL, source)
    XCTAssertEqual(preview.duration, 125.5)
    XCTAssertEqual(preview.formats.count, 2)
    XCTAssertEqual(preview.output(for: .appleMusicBest)?.codec, "AAC")
    XCTAssertEqual(preview.output(for: .appleMusicBest)?.estimatedByteCount, 2_030_000)
    XCTAssertEqual(preview.output(for: .appleVideoBest)?.codec, "HEVC")
    XCTAssertEqual(preview.output(for: .appleVideoBest)?.quality, "2160p · 60 fps")
    XCTAssertNil(preview.output(for: .custom))

    let invalid = try executableScript(
      "#!/bin/sh\nprintf 'not-json\\n'\n",
      named: "invalid-preview-downloader",
      in: root
    )
    await xctAssertThrowsErrorAsync(
      try await acquirer(downloader: invalid).preview(
        sourceURL: source,
        cookieFile: nil,
        workingDirectory: root.appendingPathComponent("invalid", isDirectory: true)
      )
    ) { error in
      XCTAssertEqual(error as? LocalAcquisitionError, .previewUnavailable)
    }
  }

  func testPresetPreviewSelectsAppleAudioCapsEfficientBitrateAndEstimatesSizes() throws {
    let formats = [
      MediaPreviewFormat(
        identifier: "aac-high", container: "m4a", videoCodec: "none",
        audioCodec: "mp4a.40.2", width: nil, height: nil, frameRate: nil,
        totalBitrate: 300, audioBitrate: 300, fileSize: nil, approximateFileSize: nil),
      MediaPreviewFormat(
        identifier: "aac-efficient", container: "m4a", videoCodec: "none",
        audioCodec: "mp4a.40.2", width: nil, height: nil, frameRate: nil,
        totalBitrate: 256, audioBitrate: 256, fileSize: nil, approximateFileSize: 3_000_000),
      MediaPreviewFormat(
        identifier: "opus", container: "webm", videoCodec: "none", audioCodec: "opus",
        width: nil, height: nil, frameRate: nil, totalBitrate: 500, audioBitrate: 500,
        fileSize: 9_000_000, approximateFileSize: nil),
      MediaPreviewFormat(
        identifier: "h264", container: "mp4", videoCodec: "avc1.640028", audioCodec: "none",
        width: 1_920, height: 1_080, frameRate: 30, totalBitrate: 5_000,
        audioBitrate: nil, fileSize: 60_000_000, approximateFileSize: nil),
    ]
    let preview = MediaPreview(
      metadata: MediaMetadata(title: "Fixture"), duration: 100, formats: formats)
    let bestAudio = try XCTUnwrap(preview.output(for: .appleMusicBest))
    XCTAssertEqual(bestAudio.quality, "300 kbps")
    XCTAssertEqual(bestAudio.estimatedByteCount, 3_750_000)
    XCTAssertTrue(bestAudio.sizeIsEstimate)
    let efficientAudio = try XCTUnwrap(preview.output(for: .appleMusicEfficient))
    XCTAssertEqual(efficientAudio.quality, "256 kbps")
    XCTAssertEqual(efficientAudio.estimatedByteCount, 3_000_000)
    let bestVideo = try XCTUnwrap(preview.output(for: .appleVideoBest))
    XCTAssertEqual(bestVideo.codec, "H.264")
    XCTAssertEqual(bestVideo.container, "MP4")
    XCTAssertEqual(bestVideo.estimatedByteCount, 63_750_000)
    XCTAssertTrue(bestVideo.sizeIsEstimate)
    XCTAssertEqual(preview.output(for: .appleVideoEfficient)?.codec, "HEVC")
  }

  func testLocalAcquirerToolDiscoveryStatusAndFailurePaths() async throws {
    let root = temporaryDirectory("EucranteAcquirerFailureTests")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let version = try executableScript(
      "#!/bin/sh\nprintf 'tool 1.0\\n'\n",
      named: "version-tool",
      in: root
    )
    let discovered = LocalMediaAcquirer.ToolPaths.discover(
      environment: [
        "EUCRANTE_YTDLP_PATH": version.path,
        "EUCRANTE_DENO_PATH": version.path,
        "EUCRANTE_FFMPEG_PATH": version.path,
      ],
      currentDirectory: root
    )
    XCTAssertEqual(discovered.ytDLP, version)
    let ready = await LocalMediaAcquirer(tools: discovered).toolStatus()
    XCTAssertTrue(ready.ready)
    XCTAssertEqual(ready.downloaderVersion, "tool 1.0")
    XCTAssertEqual(ready.runtimeVersion, "tool 1.0")
    XCTAssertEqual(ready.transcoderVersion, "tool 1.0")

    let missing = LocalMediaAcquirer.ToolPaths(
      ytDLP: root.appendingPathComponent("missing"), deno: version, ffmpeg: version)
    let missingStatus = await LocalMediaAcquirer(tools: missing).toolStatus()
    XCTAssertFalse(missingStatus.ready)
    await xctAssertThrowsErrorAsync(
      try await LocalMediaAcquirer(tools: missing).acquire(
        sourceURL: URL(string: "https://example.com")!,
        preset: .appleMusicBest,
        preferences: DownloadPreferences(),
        cookieFile: nil,
        workingDirectory: root.appendingPathComponent("missing-job"),
        progress: { _ in }
      )
    ) { error in
      XCTAssertEqual(error as? LocalAcquisitionError, .toolsMissing)
    }

    let noOutput = try executableScript(
      "#!/bin/sh\nprintf 'EUCRANTE_TITLE:\"No Output\"\\n'\n",
      named: "no-output",
      in: root
    )
    await xctAssertThrowsErrorAsync(
      try await acquirer(downloader: noOutput).acquire(
        sourceURL: URL(string: "https://example.com")!,
        preset: .appleMusicBest,
        preferences: DownloadPreferences(),
        cookieFile: nil,
        workingDirectory: root.appendingPathComponent("empty-job"),
        progress: { _ in }
      )
    ) { error in
      XCTAssertEqual(error as? LocalAcquisitionError, .outputMissing)
    }
  }

  func testDownloaderProgressParsingUsesExactOrEstimatedTotal() throws {
    let exact = try XCTUnwrap(LocalMediaAcquirer.parseProgress("EUCRANTE_PROGRESS:25:100:"))
    XCTAssertEqual(exact.fraction ?? 0, 0.25)
    XCTAssertEqual(exact.completed, 25)
    XCTAssertEqual(exact.expected, 100)

    let estimated = try XCTUnwrap(
      LocalMediaAcquirer.parseProgress("EUCRANTE_PROGRESS:150::200"))
    XCTAssertEqual(estimated.fraction ?? 0, 0.75)
    XCTAssertEqual(estimated.expected, 200)

    let clamped = try XCTUnwrap(
      LocalMediaAcquirer.parseProgress("EUCRANTE_PROGRESS:300:200:"))
    XCTAssertEqual(clamped.fraction, 1)
    XCTAssertNil(LocalMediaAcquirer.parseProgress("[download] 25%"))
    XCTAssertNil(LocalMediaAcquirer.parseProgress("EUCRANTE_PROGRESS:1:2"))
  }

  func testDownloaderErrorsAreActionableWithoutLeakingDiagnostics() {
    XCTAssertEqual(
      LocalMediaAcquirer.processError(status: 1, diagnostic: "Sign in to confirm you're not a bot"),
      .authenticationRequired
    )
    XCTAssertEqual(
      LocalMediaAcquirer.processError(status: 1, diagnostic: "HTTP Error 403: Forbidden"),
      .accessDenied
    )
    XCTAssertEqual(
      LocalMediaAcquirer.processError(
        status: 1,
        diagnostic: "Requested format is not available"
      ),
      .formatUnavailable
    )
    XCTAssertEqual(
      LocalMediaAcquirer.processError(status: 17, diagnostic: "provider detail"),
      .processFailed(17)
    )
    XCTAssertFalse(
      LocalMediaAcquirer.processError(status: 17, diagnostic: "private-token")
        .localizedDescription.contains("private-token")
    )
  }

  func testProcessRunnerStreamsEveryLineAndBoundsCapturedDiagnostics() async throws {
    let runner = LocalProcessRunner()
    let recorder = LockedLineRecorder()
    let script =
      "i=0; while [ $i -lt 350 ]; do printf 'line-%s\\n' \"$i\"; i=$((i + 1)); done; printf 'final-partial'"

    let captured = try await runner.run(
      executable: URL(fileURLWithPath: "/bin/sh"),
      arguments: ["-c", script],
      onLine: { recorder.append($0) }
    )

    XCTAssertEqual(recorder.lines.count, 351)
    XCTAssertEqual(recorder.lines.first, "line-0")
    XCTAssertEqual(recorder.lines.last, "final-partial")
    XCTAssertEqual(captured.count, LocalProcessRunner.maximumCapturedLines)
    XCTAssertEqual(captured.first, "line-151")
    XCTAssertEqual(captured.last, "final-partial")
  }

  func testProcessRunnerEscalatesCancellationForAnUnresponsiveChild() async throws {
    let runner = LocalProcessRunner()
    let clock = ContinuousClock()
    let task = Task {
      try await runner.run(
        executable: URL(fileURLWithPath: "/bin/sh"),
        arguments: ["-c", "trap '' TERM; exec /bin/sleep 30"],
        onLine: { _ in }
      )
    }
    try await Task.sleep(for: .milliseconds(100))
    let started = clock.now
    task.cancel()

    do {
      _ = try await task.value
      XCTFail("The cancelled process unexpectedly completed successfully.")
    } catch is CancellationError {
      // Expected after graceful termination escalates to SIGKILL.
    }
    XCTAssertLessThan(started.duration(to: clock.now), .seconds(3))
  }

  func testProcessRunnerUsesAJobLocalRestrictedEnvironment() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "EucranteProcessEnvironmentTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try LocalProcessRunner.prepareRestrictedEnvironment(homeDirectory: root)
    let environment = LocalProcessRunner.restrictedEnvironment(homeDirectory: root)
    let lines = try await LocalProcessRunner().run(
      executable: URL(fileURLWithPath: "/bin/sh"),
      arguments: [
        "-c", "printf '%s\\n' \"$HOME|$XDG_CONFIG_HOME|$XDG_CACHE_HOME|$DENO_DIR|$TMPDIR\"",
      ],
      environment: environment,
      onLine: { _ in }
    )

    let values = try XCTUnwrap(lines.first).split(separator: "|", omittingEmptySubsequences: false)
    XCTAssertEqual(values.count, 5)
    XCTAssertTrue(values.allSatisfy { String($0).hasPrefix(root.path) })
    XCTAssertFalse(lines[0].contains(FileManager.default.homeDirectoryForCurrentUser.path))
    for component in [".config", ".cache", ".deno", ".tmp"] {
      var isDirectory: ObjCBool = false
      XCTAssertTrue(
        FileManager.default.fileExists(
          atPath: root.appendingPathComponent(component).path,
          isDirectory: &isDirectory
        )
      )
      XCTAssertTrue(isDirectory.boolValue)
    }
    let mode = try XCTUnwrap(
      FileManager.default.attributesOfItem(atPath: root.path)[.posixPermissions] as? NSNumber
    ).intValue
    XCTAssertEqual(mode & 0o777, 0o700)
  }

  func testToolStatusTimesOutAndCancelsHungHelpers() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "EucranteHungToolTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try SecureCredentialFile.prepareDirectory(root)
    let helper = try SecureCredentialFile.write(
      Data("#!/bin/sh\nexec /bin/sleep 30\n".utf8),
      named: "hung-helper",
      to: root
    )
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700], ofItemAtPath: helper.path)
    let tools = LocalMediaAcquirer.ToolPaths(ytDLP: helper, deno: helper, ffmpeg: helper)
    let clock = ContinuousClock()
    let started = clock.now

    let status = await LocalMediaAcquirer(
      tools: tools,
      toolCheckTimeout: .milliseconds(100)
    ).toolStatus()

    XCTAssertFalse(status.ready)
    XCTAssertLessThan(started.duration(to: clock.now), .seconds(3))
  }

  func testDownloaderOutputSelectionRejectsEmptyFilesAndSymlinks() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteOutputTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data().write(to: root.appendingPathComponent("audio.m4a"))
    XCTAssertNil(try LocalMediaAcquirer.outputFile(prefix: "audio", in: root))

    let target = root.appendingPathComponent("target.m4a")
    try Data("media".utf8).write(to: target)
    let link = root.appendingPathComponent("audio.mp4")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
    XCTAssertNil(try LocalMediaAcquirer.outputFile(prefix: "audio", in: root))

    let output = root.appendingPathComponent("audio.webm")
    try Data("media".utf8).write(to: output)
    XCTAssertEqual(
      try LocalMediaAcquirer.outputFile(prefix: "audio", in: root)?.resolvingSymlinksInPath(),
      output.resolvingSymlinksInPath()
    )
  }

  func testJobStoreRoundTrip() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = JobStore(fileURL: root.appendingPathComponent("jobs.json"))
    let expected = PersistentJob(
      sourceURL: URL(string: "https://example.com/media")!,
      preset: .appleMusicEfficient,
      state: .completed,
      filename: "Example.m4a",
      outputPath: "/tmp/Example.m4a"
    )

    try store.save([expected])
    let mode = try XCTUnwrap(
      FileManager.default.attributesOfItem(
        atPath: root.appendingPathComponent("jobs.json").path
      )[.posixPermissions] as? NSNumber
    ).intValue
    XCTAssertEqual(mode & 0o777, 0o600)
    let restored = try store.load()
    XCTAssertEqual(restored.count, 1)
    XCTAssertEqual(restored.first?.id, expected.id)
    XCTAssertEqual(restored.first?.sourceURL, expected.sourceURL)
    XCTAssertEqual(restored.first?.preset, expected.preset)
    XCTAssertEqual(restored.first?.state, expected.state)
    XCTAssertEqual(restored.first?.filename, expected.filename)
    XCTAssertEqual(restored.first?.outputPath, expected.outputPath)
    try store.removeAll()
    let empty = try store.load()
    XCTAssertEqual(empty, [])
  }

  func testJobStoreSerializesConcurrentWritersWithoutCorruption() async throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteConcurrentStoreTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = JobStore(fileURL: root.appendingPathComponent("jobs.json"))

    try await withThrowingTaskGroup(of: Void.self) { group in
      for index in 0..<20 {
        group.addTask {
          let job = PersistentJob(
            sourceURL: URL(string: "https://example.com/\(index)")!,
            preset: .custom
          )
          try store.save([job])
        }
      }
      try await group.waitForAll()
    }

    let restored = try store.load()
    XCTAssertEqual(restored.count, 1)
    XCTAssertEqual(restored.first?.sourceURL.host(), "example.com")
    XCTAssertEqual(
      try XCTUnwrap(
        FileManager.default.attributesOfItem(
          atPath: root.appendingPathComponent("jobs.json").path
        )[.posixPermissions] as? NSNumber
      ).intValue & 0o777,
      0o600
    )
  }

  func testJobStorePreservesUnreadableDataBeforeReplacingIt() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteCorruptStoreTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    try SecureCredentialFile.prepareDirectory(root)
    let file = root.appendingPathComponent("jobs.json")
    let unreadable = Data(#"{"schemaVersion":1,"jobs":["broken"]}"#.utf8)
    _ = try SecureCredentialFile.write(unreadable, named: file.lastPathComponent, to: root)
    let store = JobStore(fileURL: file)
    XCTAssertThrowsError(try store.load())

    let replacement = PersistentJob(
      sourceURL: URL(string: "https://example.com/recovered")!,
      preset: .custom
    )
    try store.save([replacement])

    XCTAssertEqual(try store.load().first?.id, replacement.id)
    let backups = try FileManager.default.contentsOfDirectory(
      at: root,
      includingPropertiesForKeys: nil
    ).filter { $0.lastPathComponent.hasPrefix("jobs.corrupt-") }
    let backup = try XCTUnwrap(backups.first)
    XCTAssertEqual(try Data(contentsOf: backup), unreadable)
    let mode = try XCTUnwrap(
      FileManager.default.attributesOfItem(atPath: backup.path)[.posixPermissions] as? NSNumber
    ).intValue
    XCTAssertEqual(mode & 0o777, 0o600)
  }

  func testLegacyPreferencesDecodeWhileIgnoringRemovedCobaltFields() throws {
    let legacy = Data(
      #"{"downloadMode":"audio","videoQuality":"720","filenameStyle":"pretty","alwaysProxy":true,"subtitleLanguage":"en","youtubeVideoCodec":"vp9","audioBitrate":"64"}"#
        .utf8
    )
    let preferences = try JSONDecoder().decode(DownloadPreferences.self, from: legacy)
    XCTAssertEqual(preferences.downloadMode, .audio)
    XCTAssertEqual(preferences.videoQuality, .p720)
    XCTAssertEqual(preferences.filenameStyle, .pretty)
  }

  func testUniqueDestinationAvoidsExistingAndReservedNames() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteDestinationTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let original = root.appendingPathComponent("Track.m4a")
    try Data("one".utf8).write(to: original)
    let second = FileDestinationResolver.uniqueDestination(for: "Track.m4a", in: root)
    XCTAssertEqual(second.lastPathComponent, "Track 2.m4a")
    let third = FileDestinationResolver.uniqueDestination(
      for: "Track.m4a",
      in: root,
      reservedPaths: [second.path]
    )
    XCTAssertEqual(third.lastPathComponent, "Track 3.m4a")
  }

  func testSecureCredentialFileUsesPrivatePermissionsBeforeWriting() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteCredentialTests-\(UUID().uuidString)", isDirectory: true)
    let directory = root.appendingPathComponent("job", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let contents = Data("private-session".utf8)
    let file = try SecureCredentialFile.write(
      contents,
      named: ".credentials",
      to: directory
    )

    XCTAssertEqual(try Data(contentsOf: file), contents)
    let directoryMode = try XCTUnwrap(
      FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions] as? NSNumber
    ).intValue
    let fileMode = try XCTUnwrap(
      FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
    ).intValue
    XCTAssertEqual(directoryMode & 0o777, 0o700)
    XCTAssertEqual(fileMode & 0o777, 0o600)
  }

  func testSecureCredentialDirectoryRepairsExistingPermissions() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(
      at: root,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o755]
    )

    try SecureCredentialFile.prepareDirectory(root)

    let attributes = try FileManager.default.attributesOfItem(atPath: root.path)
    XCTAssertEqual(attributes[.posixPermissions] as? NSNumber, NSNumber(value: 0o700))
  }

  func testSecureCredentialFileRejectsPathComponents() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteCredentialTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    XCTAssertThrowsError(
      try SecureCredentialFile.write(Data(), named: "../credentials", to: root)
    ) { error in
      XCTAssertEqual(error as? SecureCredentialFileError, .invalidFilename)
    }
  }

  func testEfficientMusicPresetCreatesVerifiedAAC() async throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteMediaTests-\(UUID().uuidString)", isDirectory: true)
    let inputDirectory = root.appendingPathComponent("input", isDirectory: true)
    let outputDirectory = root.appendingPathComponent("output", isDirectory: true)
    try FileManager.default.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let input = inputDirectory.appendingPathComponent("tone.wav")
    try makeTone(at: input)
    let processed: ProcessedMedia
    do {
      processed = try await LocalMediaProcessor().process(
        input,
        preset: .appleMusicEfficient,
        suggestedFilename: "Test Tone.wav",
        destination: outputDirectory,
        progress: { _ in }
      )
    } catch MediaProcessingError.codecUnavailable {
      throw XCTSkip("The active macOS beta does not expose the system AAC encoder.")
    }

    XCTAssertEqual(processed.decision, .transcodeAAC)
    XCTAssertEqual(processed.url.pathExtension, "m4a")
    XCTAssertNotNil(processed.output.audioCodec)
    XCTAssertGreaterThan(processed.output.fileSize, 0)
  }

  func testMediaProcessorInspectsCopiesVideoProcessesAndMerges() async throws {
    let root = temporaryDirectory("EucranteMediaBranchTests")
    let inputDirectory = root.appendingPathComponent("input", isDirectory: true)
    let outputDirectory = root.appendingPathComponent("output", isDirectory: true)
    try FileManager.default.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let tone = inputDirectory.appendingPathComponent("tone.wav")
    let video = inputDirectory.appendingPathComponent("video.mp4")
    try makeTone(at: tone)
    try await makeVideo(at: video)
    let processor = LocalMediaProcessor()

    let audioInfo = try await processor.inspect(tone)
    XCTAssertNotNil(audioInfo.audioCodec)
    XCTAssertNil(audioInfo.videoCodec)
    XCTAssertEqual(audioInfo.channelCount, 2)
    XCTAssertGreaterThan(audioInfo.duration, 0)

    let customProgress = LockedProgressRecorder()
    let custom = try await processor.process(
      tone,
      preset: .custom,
      suggestedFilename: nil,
      destination: outputDirectory,
      progress: { customProgress.append($0) }
    )
    XCTAssertEqual(custom.decision, .passthrough)
    XCTAssertEqual(custom.url.lastPathComponent, "tone.wav")
    XCTAssertTrue(customProgress.values.isEmpty)

    let best = try await processor.process(
      tone,
      preset: .appleMusicBest,
      suggestedFilename: "Best Tone.wav",
      destination: outputDirectory,
      progress: { customProgress.append($0) }
    )
    XCTAssertEqual(best.decision, .passthrough)
    XCTAssertEqual(best.url.lastPathComponent, "Best Tone.wav")
    XCTAssertTrue(customProgress.values.contains(0))
    XCTAssertEqual(customProgress.values.last, 1)

    let videoInfo = try await processor.inspect(video)
    XCTAssertNotNil(videoInfo.videoCodec)
    XCTAssertEqual(videoInfo.width, 64)
    XCTAssertEqual(videoInfo.height, 64)
    XCTAssertFalse(videoInfo.isHDR)
    let videoBest = try await processor.process(
      video,
      preset: .appleVideoBest,
      suggestedFilename: "Video.mp4",
      destination: outputDirectory
    )
    XCTAssertEqual(videoBest.decision, .passthrough)
    XCTAssertNotNil(videoBest.output.videoCodec)

    let merged = try await processor.merge(
      video: video,
      audio: tone,
      filename: "Merged.webm",
      workingDirectory: outputDirectory
    )
    XCTAssertEqual(merged.lastPathComponent, "Merged.mp4")
    let mergedInfo = try await processor.inspect(merged)
    XCTAssertNotNil(mergedInfo.videoCodec)
    XCTAssertNotNil(mergedInfo.audioCodec)

    let aac = try await processor.process(
      tone, preset: .appleMusicEfficient,
      suggestedFilename: "Social Audio.m4a", destination: outputDirectory)
    let socialVideo = root.appendingPathComponent("social-video.mp4")
    try await makeVideo(at: socialVideo, duration: 1)
    let combined = try await processor.merge(
      video: socialVideo, audio: aac.url,
      filename: "Social Video.mp4", workingDirectory: outputDirectory)
    let extracted = try await processor.extractAudioIfNeeded(combined, in: outputDirectory)
    let extractedInfo = try await processor.inspect(extracted)
    XCTAssertNil(extractedInfo.videoCodec)
    XCTAssertEqual(extractedInfo.audioCodec, aac.output.audioCodec)
    XCTAssertEqual(extractedInfo.duration, aac.output.duration, accuracy: 0.1)
    let savedAudio = try await processor.process(
      extracted, preset: .appleMusicBest,
      suggestedFilename: "Extracted.m4a", destination: outputDirectory)
    XCTAssertEqual(savedAudio.decision, .passthrough)
    XCTAssertNil(savedAudio.output.videoCodec)

    await xctAssertThrowsErrorAsync(
      try await processor.merge(
        video: tone,
        audio: tone,
        filename: "Invalid.mp4",
        workingDirectory: outputDirectory
      )
    ) { error in
      XCTAssertEqual(error as? MediaProcessingError, .missingInput)
    }
  }

  func testMediaProcessorALACAndHEVCConversionBranches() async throws {
    let root = temporaryDirectory("EucranteMediaConversionTests")
    let input = root.appendingPathComponent("input", isDirectory: true)
    let output = root.appendingPathComponent("output", isDirectory: true)
    try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let lossless = input.appendingPathComponent("lossless.caf")
    let video = input.appendingPathComponent("source.mp4")
    try makeTone(at: lossless)
    try await makeVideo(at: video)
    let processor = LocalMediaProcessor()

    do {
      let alac = try await processor.process(
        lossless,
        preset: .appleMusicBest,
        suggestedFilename: "Lossless.caf",
        destination: output
      )
      XCTAssertEqual(alac.decision, .transcodeALAC)
      XCTAssertEqual(alac.url.pathExtension, "m4a")
      XCTAssertNotNil(alac.output.audioCodec)
    } catch MediaProcessingError.codecUnavailable {
      throw XCTSkip("Active macOS does not expose Apple Lossless encoder.")
    }

    do {
      let hevc = try await processor.process(
        video,
        preset: .appleVideoEfficient,
        suggestedFilename: "Efficient.mp4",
        destination: output
      )
      XCTAssertEqual(hevc.decision, .transcodeHEVC)
      XCTAssertEqual(hevc.url.pathExtension, "mp4")
      XCTAssertTrue(["hvc1", "hev1"].contains(hevc.output.videoCodec?.lowercased() ?? ""))
    } catch MediaProcessingError.codecUnavailable {
      throw XCTSkip("Active macOS does not expose HEVC encoder.")
    }
  }

  func testPublicErrorMessagesCoverEveryCase() {
    let acquisitionErrors: [LocalAcquisitionError] = [
      .toolsMissing, .processFailed(1), .authenticationRequired, .accessDenied,
      .formatUnavailable, .outputMissing, .previewUnavailable,
    ]
    XCTAssertTrue(acquisitionErrors.allSatisfy { $0.errorDescription?.isEmpty == false })

    let transcodeErrors: [AppleVideoTranscodeError] = [
      .toolMissing, .failed(""), .failed("detail"), .outputMissing,
    ]
    XCTAssertTrue(transcodeErrors.allSatisfy { $0.errorDescription?.isEmpty == false })
    XCTAssertFalse(AppleVideoTranscodeError.failed("").localizedDescription.contains("detail"))
    XCTAssertTrue(AppleVideoTranscodeError.failed("detail").localizedDescription.contains("detail"))

    let processingErrors: [MediaProcessingError] = [
      .missingInput, .missingAudio, .exportUnavailable, .unsupportedOutput, .codecUnavailable,
      .reader, .writer, .file("detail"), .export("detail"), .verification("detail"),
      .unsupportedOperation("detail"),
    ]
    XCTAssertTrue(processingErrors.allSatisfy { $0.errorDescription?.isEmpty == false })
    XCTAssertFalse(
      MediaProcessingError.file("private detail").localizedDescription.contains("private detail"))
    XCTAssertTrue(MediaProcessingError.export("detail").localizedDescription.contains("detail"))
  }

  func testMediaProcessorDecisionSizingAndVerificationRules() throws {
    let wav = URL(fileURLWithPath: "/tmp/source.wav")
    let caf = URL(fileURLWithPath: "/tmp/source.caf")
    let m4a = URL(fileURLWithPath: "/tmp/source.m4a")
    let mp4 = URL(fileURLWithPath: "/tmp/source.mp4")
    let webm = URL(fileURLWithPath: "/tmp/source.webm")
    let pcm = mediaInfo(audioCodec: "lpcm")
    let aac = mediaInfo(audioCodec: "aac ", audioBitrate: 256_000)
    let highAAC = mediaInfo(audioCodec: "aac ", audioBitrate: 320_000)
    let avc = mediaInfo(videoCodec: "avc1", videoBitrate: 5_000_000, width: 1_920, height: 1_080)
    let hevc = mediaInfo(videoCodec: "hvc1", videoBitrate: 2_000_000, width: 1_920, height: 1_080)

    XCTAssertEqual(
      LocalMediaProcessor.decision(for: wav, preset: .appleMusicBest, info: pcm), .passthrough)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: caf, preset: .appleMusicBest, info: pcm), .transcodeALAC)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: webm, preset: .appleMusicBest, info: aac), .transcodeAAC)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: m4a, preset: .appleMusicEfficient, info: aac),
      .passthrough)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: m4a, preset: .appleMusicEfficient, info: highAAC),
      .transcodeAAC)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: mp4, preset: .appleVideoBest, info: avc), .passthrough)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: webm, preset: .appleVideoBest, info: avc), .transcodeHEVC)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: mp4, preset: .appleVideoEfficient, info: hevc),
      .passthrough)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: mp4, preset: .appleVideoEfficient, info: avc),
      .transcodeHEVC)
    XCTAssertEqual(
      LocalMediaProcessor.decision(for: webm, preset: .custom, info: avc), .passthrough)

    XCTAssertTrue(LocalMediaProcessor.isLossless("flac"))
    XCTAssertFalse(LocalMediaProcessor.isLossless("aac "))
    XCTAssertFalse(LocalMediaProcessor.isLossless(nil))
    XCTAssertEqual(
      LocalMediaProcessor.hevcPreset(for: mediaInfo(width: 1_920, height: 1_080)),
      AVAssetExportPresetHEVC1920x1080)
    XCTAssertEqual(
      LocalMediaProcessor.hevcPreset(for: mediaInfo(width: 3_840, height: 2_160)),
      AVAssetExportPresetHEVC3840x2160)
    XCTAssertEqual(
      LocalMediaProcessor.hevcPreset(for: mediaInfo(width: 7_680, height: 4_320)),
      AVAssetExportPresetHEVCHighestQuality)
    XCTAssertGreaterThan(
      LocalMediaProcessor.efficientVideoBitrate(
        mediaInfo(width: 3_840, height: 2_160, frameRate: 60, isHDR: true)),
      LocalMediaProcessor.efficientVideoBitrate(
        mediaInfo(width: 1_920, height: 1_080, frameRate: 30, isHDR: false)))

    let goodAudio = mediaInfo(audioCodec: "aac ", sampleRate: 44_100)
    XCTAssertNoThrow(
      try LocalMediaProcessor.verify(
        source: goodAudio, output: goodAudio, preset: .appleMusicBest, decision: .passthrough))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodAudio,
        output: mediaInfo(duration: 0, fileSize: 0, audioCodec: "aac "),
        preset: .appleMusicBest,
        decision: .passthrough))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodAudio,
        output: mediaInfo(),
        preset: .appleMusicBest,
        decision: .passthrough))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodAudio,
        output: mediaInfo(audioCodec: "aac ", sampleRate: 96_000),
        preset: .appleMusicBest,
        decision: .transcodeAAC))

    let goodVideo = mediaInfo(videoCodec: "hvc1", width: 1_920, height: 1_080)
    XCTAssertNoThrow(
      try LocalMediaProcessor.verify(
        source: goodVideo, output: goodVideo, preset: .appleVideoBest,
        decision: .passthrough))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodVideo, output: mediaInfo(), preset: .appleVideoBest,
        decision: .passthrough))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodVideo,
        output: mediaInfo(videoCodec: "hvc1", width: 2_000, height: 1_080),
        preset: .appleVideoBest,
        decision: .transcodeHEVC))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: goodVideo,
        output: mediaInfo(videoCodec: "hvc1", width: 1_920, height: 1_200),
        preset: .appleVideoBest,
        decision: .transcodeHEVC))
    XCTAssertThrowsError(
      try LocalMediaProcessor.verify(
        source: mediaInfo(videoCodec: "hvc1", width: 1_920, height: 1_080, isHDR: true),
        output: goodVideo,
        preset: .appleVideoBest,
        decision: .transcodeHEVC))
  }

  func testConcurrentSavesReserveDistinctDestinationNames() async throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("EucranteConcurrentTests-\(UUID().uuidString)", isDirectory: true)
    let inputDirectory = root.appendingPathComponent("input", isDirectory: true)
    let outputDirectory = root.appendingPathComponent("output", isDirectory: true)
    try FileManager.default.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let input = inputDirectory.appendingPathComponent("tone.wav")
    try makeTone(at: input)
    let processor = LocalMediaProcessor()
    do {
      async let first = processor.process(
        input,
        preset: .appleMusicEfficient,
        suggestedFilename: "Same Track.wav",
        destination: outputDirectory
      )
      async let second = processor.process(
        input,
        preset: .appleMusicEfficient,
        suggestedFilename: "Same Track.wav",
        destination: outputDirectory
      )
      let (firstResult, secondResult) = try await (first, second)
      let outputs = [firstResult.url, secondResult.url]
      XCTAssertEqual(Set(outputs.map(\.lastPathComponent)).count, 2)
      XCTAssertTrue(outputs.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    } catch MediaProcessingError.codecUnavailable {
      throw XCTSkip("The active macOS beta does not expose the system AAC encoder.")
    }
  }

  private func temporaryDirectory(_ prefix: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(
      "\(prefix)-\(UUID().uuidString)", isDirectory: true)
  }

  private func mediaInfo(
    duration: Double = 1,
    fileSize: Int64 = 1,
    audioCodec: String? = nil,
    audioBitrate: Double? = nil,
    sampleRate: Double? = nil,
    channelCount: Int? = nil,
    videoCodec: String? = nil,
    videoBitrate: Double? = nil,
    width: Int? = nil,
    height: Int? = nil,
    frameRate: Double? = nil,
    isHDR: Bool = false
  ) -> MediaFileInfo {
    MediaFileInfo(
      duration: duration,
      fileSize: fileSize,
      audioCodec: audioCodec,
      audioBitrate: audioBitrate,
      sampleRate: sampleRate,
      channelCount: channelCount,
      videoCodec: videoCodec,
      videoBitrate: videoBitrate,
      width: width,
      height: height,
      frameRate: frameRate,
      isHDR: isHDR
    )
  }

  private func executableScript(_ source: String, named name: String, in directory: URL) throws
    -> URL
  {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(name)
    try Data(source.utf8).write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    return url
  }

  private func downloaderScript(codec: String, in directory: URL, name: String) throws -> URL {
    try executableScript(
      """
      #!/bin/sh
      output=''
      selector=''
      while [ "$#" -gt 0 ]; do
        if [ "$1" = '--output' ]; then
          output="$2"
          shift 2
        elif [ "$1" = '--format' ]; then
          selector="$2"
          shift 2
        else
          shift
        fi
      done
      printf 'call\\n' >> "${output%/*}/.invocations"
      case "$selector" in
        *',('*) tracks='video audio' ;;
        *bestvideo*) tracks='video' ;;
        *) tracks='audio' ;;
      esac
      index=0
      for track in $tracks; do
      index=$((index + 1))
      number=$(printf '%02d' "$index")
      case "$track" in
        video) extension='mp4' ;;
        *) extension='m4a' ;;
      esac
      file=$(printf '%s' "$output" | sed "s/%(autonumber)02d/$number/;s/%(ext)s/$extension/")
      printf 'media' > "$file"
      printf '%s\n' \
        "EUCRANTE_BEGIN:$index" \
        'EUCRANTE_TITLE:"Provider Title"' \
        'EUCRANTE_TRACK:"Track Name"' \
        'EUCRANTE_ARTIST:"Test Artist"' \
        'EUCRANTE_CREATOR:"Test Creator"' \
        'EUCRANTE_ALBUM:"Test Album"' \
        'EUCRANTE_ALBUM_ARTIST:"Album Artist"' \
        'EUCRANTE_COMPOSER:"Composer"' \
        'EUCRANTE_GENRE:"Electronic"' \
        'EUCRANTE_RELEASE_DATE:"20230102"' \
        'EUCRANTE_RELEASE_YEAR:2024' \
        'EUCRANTE_TRACK_NUMBER:"2"' \
        'EUCRANTE_TRACK_COUNT:9' \
        'EUCRANTE_DISC_NUMBER:1' \
        'EUCRANTE_DISC_COUNT:"2"' \
        'EUCRANTE_DESCRIPTION:"Description"' \
        'EUCRANTE_THUMBNAIL:"https://example.com/cover.webp"' \
        'EUCRANTE_ID:"fixture-id"' \
        'EUCRANTE_VCODEC:"\(codec)"' \
        'EUCRANTE_DURATION:"123.5"' \
        'EUCRANTE_PROGRESS:50:100:' \
        'EUCRANTE_PROGRESS:100:100:'
      if [ "$track" = 'audio' ]; then printf '%s\\n' 'EUCRANTE_VCODEC:"none"'; fi
      printf '%s\\n' "EUCRANTE_END:$index"
      done
      """,
      named: name,
      in: directory
    )
  }

  private func acquirer(downloader: URL) -> LocalMediaAcquirer {
    LocalMediaAcquirer(
      tools: LocalMediaAcquirer.ToolPaths(
        ytDLP: downloader,
        deno: downloader,
        ffmpeg: downloader
      )
    )
  }

  private func makeTone(at url: URL) throws {
    let sampleRate = 44_100.0
    let format = try XCTUnwrap(
      AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
    let frames = AVAudioFrameCount(sampleRate / 4)
    let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    for channel in 0..<Int(format.channelCount) {
      guard let samples = buffer.floatChannelData?[channel] else { continue }
      for frame in 0..<Int(frames) {
        samples[frame] = Float(sin(2 * .pi * 440 * Double(frame) / sampleRate) * 0.15)
      }
    }
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    try file.write(from: buffer)
  }

  private func makeVideo(at url: URL, duration: Double? = nil) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 64,
        AVVideoHeightKey: 64,
      ]
    )
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 64,
        kCVPixelBufferHeightKey as String: 64,
      ]
    )
    XCTAssertTrue(writer.canAdd(input))
    writer.add(input)
    XCTAssertTrue(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    var pixelBuffer: CVPixelBuffer?
    XCTAssertEqual(
      CVPixelBufferCreate(
        kCFAllocatorDefault,
        64,
        64,
        kCVPixelFormatType_32BGRA,
        nil,
        &pixelBuffer
      ),
      kCVReturnSuccess
    )
    let buffer = try XCTUnwrap(pixelBuffer)
    CVPixelBufferLockBaseAddress(buffer, [])
    if let base = CVPixelBufferGetBaseAddress(buffer) {
      memset(base, 0x40, CVPixelBufferGetDataSize(buffer))
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    while !input.isReadyForMoreMediaData {
      try await Task.sleep(for: .milliseconds(5))
    }
    XCTAssertTrue(adaptor.append(buffer, withPresentationTime: .zero))
    if let duration {
      writer.endSession(atSourceTime: CMTime(seconds: duration, preferredTimescale: 600))
    }
    input.markAsFinished()
    await withCheckedContinuation { continuation in
      writer.finishWriting { continuation.resume() }
    }
    XCTAssertEqual(writer.status, .completed, writer.error?.localizedDescription ?? "")
  }
}

private final class LockedLineRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var values: [String] = []

  var lines: [String] { lock.withLock { values } }

  func append(_ value: String) {
    lock.withLock { values.append(value) }
  }
}

private final class LockedProgressRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [Double] = []

  var values: [Double] { lock.withLock { stored } }

  func append(_ value: Double) {
    lock.withLock { stored.append(value) }
  }
}

private func xctAssertThrowsErrorAsync<T>(
  _ expression: @autoclosure () async throws -> T,
  _ handler: (Error) -> Void = { _ in }
) async {
  do {
    _ = try await expression()
    XCTFail("Expected expression to throw")
  } catch {
    handler(error)
  }
}
