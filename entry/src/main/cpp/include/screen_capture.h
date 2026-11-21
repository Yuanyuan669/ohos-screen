#ifndef OH_SCREEN_CAPTURE_H
#define OH_SCREEN_CAPTURE_H

#include <cstdint>
#include <string>

namespace ohscreen {

enum class OutputMode : int32_t {
    PREVIEW = 0,
    SCREENSHOT = 1,
    RECORD = 2,
    STREAM = 3
};

enum class ImageFormat : int32_t {
    PNG = 0,
    JPEG = 1,
    WEBP = 2
};

struct CaptureConfig {
    OutputMode mode = OutputMode::PREVIEW;
    int32_t width = 0;
    int32_t height = 0;
    int32_t fps = 0;
    int32_t bitrate = 0;
    ImageFormat format = ImageFormat::PNG;
    int32_t quality = 95;
    bool audio = false;
    std::string outputPath;
};

struct CaptureStats {
    int64_t frames = 0;
    int64_t bytes = 0;
    double fps = 0.0;
    int32_t width = 0;
    int32_t height = 0;
};

// Shared capture pipeline is implemented by src/screencap.cpp.
// Screenshot and record modes will reuse the same AVScreenCapture callback.
int32_t StartPreview(const CaptureConfig& config);
void StopCapture();
CaptureStats GetStats();

// TODO: content-level high-resolution screenshot (Scale 2x, PNG output).
int32_t CaptureScreenshot(const CaptureConfig& config);
// TODO: local MP4 recording (H264 + muxer).
int32_t StartRecording(const CaptureConfig& config);
int32_t StopRecording();

} // namespace ohscreen

#endif // OH_SCREEN_CAPTURE_H
