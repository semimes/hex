import CoreML
import FluidAudio
import Foundation

/// Gets GigaAM Multilingual v2 (`MultilingualModel.gigaAM`) onto the iPhone for `GigaAMRuntime`:
/// a pinned revision of ilsvls's int8 Core ML conversion, file by file, each resumed from its
/// `.partial` and checked by size and SHA-256. The encoder's five stages arrive as Core ML
/// packages, which the keyboard can't compile, so Hex compiles each here and deletes its package
/// before getting the next.
nonisolated enum GigaAMModel {
    struct File {
        /// Under the model's folder; a stage's files are inside its `.mlpackage`.
        let path: String
        let bytes: Int64
        let sha256: String
    }

    static let source = URL(
        string: "https://huggingface.co/ilsvls/gigaam-multilingual-v2-int8-coreml/resolve/85430bb0be8cda3a04997705fa873aff5b3d408e"
    )!

    /// What the runtime reads beside the encoder.
    static let headFiles = [
        File(
            path: "e2e.f32", bytes: 15_335_148,
            sha256: "8b0ef6c68fce2381b987246e1737880126323fb3b735db3379adda587090e815"
        ),
        File(
            path: "mel.f32", bytes: 41_216,
            sha256: "03f0c05dba900b44f54d816789838e498908cd4ee492ef231f8459c61a5158ac"
        ),
        File(
            path: "window.f32", bytes: 1_280,
            sha256: "42e25fcba0bf1e83f24f71368f6ccedef245e6faeac6ec2b9ebabb6cf6e66705"
        ),
        File(
            path: "languages.f32", bytes: 11_264,
            sha256: "c3832a5da4f39814562ac910b5802f86a4b2e29754594543c43b22158dd86a1d"
        ),
        File(
            path: "runtime.json", bytes: 50_754,
            sha256: "4342fc14f50adcb7fbb7e448d61fbabb870b018501eb032f38f75a70907d2c0f"
        ),
    ]

    /// Each stage's package: its manifest, model and weights.
    static let stageFiles = [
        [
            File(
                path: "stage-00.mlpackage/Manifest.json", bytes: 617,
                sha256: "bb3336ebbb217168b561edd31a98281141426de375425402adcd095d312705d3"
            ),
            File(
                path: "stage-00.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes: 946_529,
                sha256: "75ca9cdc1ad406f94e9b36b94a6df7efe2d8d27ea4a5ba8ae0163c91cb875ea8"
            ),
            File(
                path: "stage-00.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes: 161_447_040,
                sha256: "95d056fcd6a7da55c8bb6fa00c1175b8d22159093531c9ca92879007e21a5ce2"
            ),
        ],
        [
            File(
                path: "stage-01.mlpackage/Manifest.json", bytes: 617,
                sha256: "4ba9f7ea95b5b2dca442d2370db3aba72c41b489dae1bcd626e777ebac50ba02"
            ),
            File(
                path: "stage-01.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes: 735_373,
                sha256: "3594e6be41733717f7cfecc2b568bb30003ffa8090816e885705fbb73c5f44d9"
            ),
            File(
                path: "stage-01.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes: 168_516_288,
                sha256: "99f60b8a0dbf1b9a91643e9f5eddc2571f755dc1a96171cbe974587c4623dd45"
            ),
        ],
        [
            File(
                path: "stage-02.mlpackage/Manifest.json", bytes: 617,
                sha256: "2948811940bc3878ef6c249cc2904654821b413c8da5e8f3c65b466a2df45cb0"
            ),
            File(
                path: "stage-02.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes: 719_064,
                sha256: "739585cd382e7d71c5f759d3fb652c167774f07918ac5315cce787aca09fd556"
            ),
            File(
                path: "stage-02.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes: 173_295_104,
                sha256: "38f89c4a2c4f739c6ab9be9bd648f871630e5798390693474a82c9d473f08f6e"
            ),
        ],
        [
            File(
                path: "stage-03.mlpackage/Manifest.json", bytes: 617,
                sha256: "1b7ccb731c0231cc19e139b076dc20431442b35845840e4489e6035bb34f8138"
            ),
            File(
                path: "stage-03.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes: 727_988,
                sha256: "9a7ad93d8715aabc61aee432b6e893514e1a65dcb2850f6b8958cc398f2519a2"
            ),
            File(
                path: "stage-03.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes: 160_249_280,
                sha256: "ccb9764c39cc2ac2fa0d248624867b6951974a869b8d355d368dc5b58355ed98"
            ),
        ],
        [
            File(
                path: "stage-04.mlpackage/Manifest.json", bytes: 617,
                sha256: "1650cce96cc18e6192e5d200dc971b4baf37c3c08ca01dbcb0da704a1c27a4b6"
            ),
            File(
                path: "stage-04.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes: 597_113,
                sha256: "720854c7ffa71afa3b218cbc064d3fef0226fbc3f113ed479ded0bd4fb21eac3"
            ),
            File(
                path: "stage-04.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes: 111_138_368,
                sha256: "3526fcf163a01fb9e34e1eab9bd0f211e542ecc594614c1d132d5d4b157237e2"
            ),
        ],
    ]

    static let bytes = (headFiles + stageFiles.joined()).reduce(Int64(0)) { $0 + $1.bytes }

    static func isDownloaded(in directory: URL) -> Bool {
        (headFiles.map(\.path) + stageFiles.indices.map(compiledName)).allSatisfy {
            FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
    }

    /// Gets what is missing. `progress` receives the bytes of the finished files and of the one
    /// arriving.
    static func download(
        to directory: URL,
        headFiles: [File] = headFiles,
        stageFiles: [[File]] = stageFiles,
        fetch: @Sendable (File, URL, @escaping @Sendable (Int64) -> Void) async throws -> Void = fetch,
        compile: @escaping @Sendable (URL) async throws -> URL = { try await MLModel.compileModel(at: $0) },
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let fm = FileManager.default
        var done: Int64 = 0
        func get(_ file: File) async throws {
            let destination = directory.appendingPathComponent(file.path)
            if !fm.fileExists(atPath: destination.path) {
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                let partial = destination.appendingPathExtension("partial")
                let before = done
                try await fetch(file, partial) { progress(before + $0) }
                try Task.checkCancellation()
                guard CleanupV3ModelStore.fileSize(of: partial) == file.bytes,
                      try CleanupV3ModelStore.sha256(of: partial) == file.sha256 else {
                    try? fm.removeItem(at: partial)
                    throw DownloadError.invalidArtifact(path: file.path, reason: "size or checksum")
                }
                try fm.moveItem(at: partial, to: destination)
            }
            done += file.bytes
            progress(done)
        }

        for file in headFiles { try await get(file) }
        for (index, files) in stageFiles.enumerated() {
            let compiled = directory.appendingPathComponent(compiledName(index))
            let package = directory.appendingPathComponent(packageName(index))
            guard !fm.fileExists(atPath: compiled.path) else {
                try? fm.removeItem(at: package)
                done += files.reduce(0) { $0 + $1.bytes }
                progress(done)
                continue
            }
            for file in files { try await get(file) }
            // Nothing arrives while it compiles: a byte a second says it hasn't stalled
            // (`ParakeetUltraDownload.stallLimit`).
            let arrived = done
            let alive = Task {
                var extra: Int64 = 0
                while (try? await Task.sleep(for: .seconds(1))) != nil {
                    extra += 1
                    progress(arrived + extra)
                }
            }
            defer { alive.cancel() }
            let built = try await compile(package)
            try fm.moveItem(at: built, to: compiled)
            try? fm.removeItem(at: package)
        }
    }

    static func compiledName(_ stage: Int) -> String { "\(GigaAMRuntime.stageName(stage)).mlmodelc" }
    static func packageName(_ stage: Int) -> String { "\(GigaAMRuntime.stageName(stage)).mlpackage" }

    /// The server's refusals become FluidAudio's errors, which `ParakeetUltraDownload` knows how
    /// to say and when to try again.
    static func fetch(_ file: File, to partial: URL, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let folder = file.path.contains("/") ? "encoder-shared/" : ""
        do {
            try await CohereNanoInstaller.fetch(
                source.appendingPathComponent(folder + file.path), bytes: file.bytes, to: partial
            ) { bytes, _ in progress(bytes) }
        } catch CohereNanoInstaller.InstallError.badStatus(let status) {
            throw DownloadError.rateLimited(statusCode: status, message: file.path)
        } catch is CohereNanoInstaller.InstallError {
            try? FileManager.default.removeItem(at: partial)
            throw DownloadError.invalidArtifact(path: file.path, reason: "size")
        }
    }
}
