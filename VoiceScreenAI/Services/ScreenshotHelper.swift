import Foundation
import Photos
import UIKit

enum ScreenshotHelper {
    static func fetchLatestScreenshot(maxAgeSeconds: TimeInterval = 600) async -> UIImage? {
        let currentStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let status: PHAuthorizationStatus
        if currentStatus == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        } else {
            status = currentStatus
        }

        guard status == .authorized || status == .limited else {
            return nil
        }

        let options = PHFetchOptions()
        options.fetchLimit = 1
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(
            format: "mediaType == %d AND ((mediaSubtype & %d) != 0)",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )

        let assets = PHAsset.fetchAssets(with: options)
        guard let asset = assets.firstObject else {
            return nil
        }

        if let created = asset.creationDate, Date().timeIntervalSince(created) > maxAgeSeconds {
            return nil
        }

        return await withCheckedContinuation { continuation in
            let reqOptions = PHImageRequestOptions()
            reqOptions.isNetworkAccessAllowed = true
            reqOptions.deliveryMode = .highQualityFormat
            reqOptions.resizeMode = .fast
            reqOptions.isSynchronous = false

            let targetSize = CGSize(width: 1080, height: 2340)
            var resumed = false

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFit,
                options: reqOptions
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded && !resumed {
                    resumed = true
                    continuation.resume(returning: image)
                }
            }
        }
    }

    static func prepareJPEGData(from image: UIImage, maxDimension: CGFloat = 1024, quality: CGFloat = 0.65) -> Data? {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > 0 else { return image.jpegData(compressionQuality: quality) }

        let scale = maxSide > maxDimension ? maxDimension / maxSide : 1.0
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
