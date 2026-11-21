#include <napi/native_api.h>
#include <hilog/log.h>
#include <native_buffer/native_buffer.h>
#include <multimedia/player_framework/native_avscreen_capture.h>
#include <multimedia/player_framework/native_avscreen_capture_base.h>
#include "x264.h"

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>
#include <cerrno>

#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x3200
#define LOG_TAG "SCREENCAP"

namespace {
constexpr int CAP_WIDTH = 1080;
constexpr int CAP_HEIGHT = 2408;

struct EncoderProfile {
    int width = 540;
    int height = 1204;
    int fps = 20;
    int bitrate = 2000000;
};

EncoderProfile g_profile;

bool ParseProfile(const std::string &text, EncoderProfile &profile)
{
    EncoderProfile parsed;
    if (text.empty() || text == "540p") {
        parsed = {540, 1204, 20, 2000000};
    } else if (text == "180p") {
        parsed = {180, 402, 20, 600000};
    } else if (text == "360p") {
        parsed = {360, 802, 20, 1200000};
    } else {
        int width = 0;
        int height = 0;
        int kbps = 0;
        if (sscanf(text.c_str(), "%dx%d@%d", &width, &height, &kbps) < 2) {
            return false;
        }
        parsed.width = width;
        parsed.height = height;
        parsed.fps = 20;
        parsed.bitrate = kbps > 0 ? kbps * 1000 : 2000000;
    }
    parsed.width &= ~1;
    parsed.height &= ~1;
    if (parsed.width < 64 || parsed.height < 64 || parsed.width > CAP_WIDTH || parsed.height > CAP_HEIGHT) {
        return false;
    }
    profile = parsed;
    return true;
}

OH_AVScreenCapture *g_capture = nullptr;
FILE *g_outFile = nullptr;
std::string g_outPath;
std::string g_basePath;

x264_t *g_encoder = nullptr;
x264_picture_t g_pic {};
x264_picture_t g_picOut {};
std::mutex g_encMutex;

int g_listenFd = -1;
int g_port = 8766;
std::thread g_acceptThread;
std::atomic<bool> g_serverRunning{false};
std::mutex g_clientMutex;
std::vector<int> g_clients;
std::string g_sps;
std::string g_pps;

std::atomic<bool> g_running{false};
std::atomic<int> g_capFrames{0};
std::atomic<int> g_encFrames{0};
std::atomic<int> g_encBytes{0};
std::atomic<int> g_encError{0};
std::atomic<int> g_error{0};
std::atomic<int> g_width{0};
std::atomic<int> g_height{0};
std::atomic<int> g_stride{0};
std::atomic<int> g_format{0};
std::atomic<uint64_t> g_checksum{0};
std::atomic<int64_t> g_startNs{0};
std::atomic<int64_t> g_lastNs{0};

int64_t NowNs()
{
    return std::chrono::duration_cast<std::chrono::nanoseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
}

inline uint8_t Clip8(int v)
{
    return static_cast<uint8_t>(v < 0 ? 0 : (v > 255 ? 255 : v));
}

void CloseClients()
{
    std::lock_guard<std::mutex> lock(g_clientMutex);
    for (int fd : g_clients) {
        close(fd);
    }
    g_clients.clear();
}

void AcceptLoop()
{
    while (g_serverRunning.load()) {
        sockaddr_in addr {};
        socklen_t len = sizeof(addr);
        int fd = accept(g_listenFd, reinterpret_cast<sockaddr *>(&addr), &len);
        if (fd < 0) {
            usleep(50000);
            continue;
        }
        int flags = fcntl(fd, F_GETFL, 0);
        fcntl(fd, F_SETFL, flags | O_NONBLOCK);
        {
            std::lock_guard<std::mutex> lock(g_clientMutex);
            g_clients.push_back(fd);
            if (!g_sps.empty()) {
                send(fd, g_sps.data(), g_sps.size(), MSG_NOSIGNAL);
            }
            if (!g_pps.empty()) {
                send(fd, g_pps.data(), g_pps.size(), MSG_NOSIGNAL);
            }
        }
        OH_LOG_INFO(LOG_APP, "client connected");
    }
}

bool StartServer(int port)
{
    g_listenFd = socket(AF_INET, SOCK_STREAM, 0);
    if (g_listenFd < 0) {
        return false;
    }
    int yes = 1;
    setsockopt(g_listenFd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    sockaddr_in addr {};
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    addr.sin_port = htons(port);
    if (bind(g_listenFd, reinterpret_cast<sockaddr *>(&addr), sizeof(addr)) < 0) {
        close(g_listenFd);
        g_listenFd = -1;
        return false;
    }
    if (listen(g_listenFd, 4) < 0) {
        close(g_listenFd);
        g_listenFd = -1;
        return false;
    }
    g_serverRunning.store(true);
    g_acceptThread = std::thread(AcceptLoop);
    OH_LOG_INFO(LOG_APP, "h264 tcp server on %{public}d", port);
    return true;
}

void StopServer()
{
    g_serverRunning.store(false);
    if (g_listenFd >= 0) {
        close(g_listenFd);
        g_listenFd = -1;
    }
    if (g_acceptThread.joinable()) {
        g_acceptThread.join();
    }
    CloseClients();
}

void Broadcast(const uint8_t *data, size_t size)
{
    std::lock_guard<std::mutex> lock(g_clientMutex);
    for (size_t i = 0; i < g_clients.size();) {
        int fd = g_clients[i];
        ssize_t sent = send(fd, data, size, MSG_NOSIGNAL | MSG_DONTWAIT);
        if (sent < 0 && errno != EAGAIN && errno != EWOULDBLOCK) {
            close(fd);
            g_clients.erase(g_clients.begin() + static_cast<long>(i));
            continue;
        }
        i++;
    }
}

void OnCaptureError(OH_AVScreenCapture *capture, int32_t errorCode)
{
    (void)capture;
    g_error.store(errorCode);
    g_running.store(false);
    OH_LOG_ERROR(LOG_APP, "capture error %{public}d", errorCode);
}

void OnCaptureAudio(OH_AVScreenCapture *capture, bool isReady, OH_AudioCaptureSourceType type)
{
    (void)capture;
    (void)isReady;
    (void)type;
}

bool EncodeFrame(const uint8_t *src, int width, int height, int stride)
{
    if (g_encoder == nullptr) {
        return false;
    }
    std::lock_guard<std::mutex> lock(g_encMutex);
    uint8_t *yp = g_pic.img.plane[0];
    uint8_t *up = g_pic.img.plane[1];
    uint8_t *vp = g_pic.img.plane[2];
    int ys = g_pic.img.i_stride[0];
    int us = g_pic.img.i_stride[1];
    int vs = g_pic.img.i_stride[2];
    for (int oy = 0; oy < g_profile.height; oy++) {
        int sy = oy * height / g_profile.height;
        const uint8_t *row = src + static_cast<size_t>(sy) * stride;
        uint8_t *dst = yp + static_cast<size_t>(oy) * ys;
        for (int ox = 0; ox < g_profile.width; ox++) {
            int sx = ox * width / g_profile.width;
            const uint8_t *p = row + static_cast<size_t>(sx) * 4;
            int r = p[0];
            int g = p[1];
            int b = p[2];
            dst[ox] = Clip8(((66 * r + 129 * g + 25 * b + 128) >> 8) + 16);
        }
    }
    for (int oy = 0; oy < g_profile.height / 2; oy++) {
        int sy = (oy * 2) * height / g_profile.height;
        const uint8_t *row = src + static_cast<size_t>(sy) * stride;
        uint8_t *ud = up + static_cast<size_t>(oy) * us;
        uint8_t *vd = vp + static_cast<size_t>(oy) * vs;
        for (int ox = 0; ox < g_profile.width / 2; ox++) {
            int sx = (ox * 2) * width / g_profile.width;
            const uint8_t *p = row + static_cast<size_t>(sx) * 4;
            int r = p[0];
            int g = p[1];
            int b = p[2];
            ud[ox] = Clip8(((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128);
            vd[ox] = Clip8(((112 * r - 94 * g - 18 * b + 128) >> 8) + 128);
        }
    }
    g_pic.i_pts = g_encFrames.load();
    x264_nal_t *nals = nullptr;
    int nalCount = 0;
    int size = x264_encoder_encode(g_encoder, &nals, &nalCount, &g_pic, &g_picOut);
    if (size < 0) {
        g_encError.store(size);
        return false;
    }
    if (size > 0 && nals != nullptr) {
        for (int i = 0; i < nalCount; i++) {
            if (nals[i].i_payload <= 0 || nals[i].p_payload == nullptr) {
                continue;
            }
            if (g_outFile != nullptr) {
                fwrite(nals[i].p_payload, 1, static_cast<size_t>(nals[i].i_payload), g_outFile);
            }
            const uint8_t *payload = nals[i].p_payload;
            size_t payloadSize = static_cast<size_t>(nals[i].i_payload);
            size_t offset = (payloadSize > 4 && payload[0] == 0 && payload[1] == 0 &&
                payload[2] == 0 && payload[3] == 1) ? 4 : 3;
            if (payloadSize > offset) {
                int nalType = payload[offset] & 0x1f;
                if (nalType == 7) {
                    g_sps.assign(reinterpret_cast<const char *>(payload), payloadSize);
                } else if (nalType == 8) {
                    g_pps.assign(reinterpret_cast<const char *>(payload), payloadSize);
                }
            }
            Broadcast(payload, payloadSize);
            g_encBytes.fetch_add(nals[i].i_payload);
        }
        if (g_outFile != nullptr) {
            fflush(g_outFile);
        }
        g_encFrames.fetch_add(1);
    }
    return true;
}

void OnCaptureVideo(OH_AVScreenCapture *capture, bool isReady)
{
    if (!isReady || !g_running.load()) {
        return;
    }
    int32_t fence = -1;
    int64_t timestamp = 0;
    OH_Rect region {};
    OH_NativeBuffer *buffer = OH_AVScreenCapture_AcquireVideoBuffer(capture, &fence, &timestamp, &region);
    if (buffer == nullptr) {
        return;
    }
    OH_NativeBuffer_Config config {};
    OH_NativeBuffer_GetConfig(buffer, &config);
    void *addr = nullptr;
    if (OH_NativeBuffer_Map(buffer, &addr) == 0 && addr != nullptr) {
        if (g_capFrames.load() == 0 && config.width > 0 && config.height > 0 && config.stride > 0) {
            const uint8_t *p = static_cast<const uint8_t *>(addr);
            size_t bytes = static_cast<size_t>(config.stride) * static_cast<size_t>(config.height);
            if (bytes > 8192) {
                bytes = 8192;
            }
            uint64_t sum = 0;
            for (size_t i = 0; i < bytes; i++) {
                sum += p[i];
            }
            g_checksum.store(sum);
            OH_LOG_INFO(LOG_APP, "first frame %{public}dx%{public}d stride=%{public}d fmt=%{public}d",
                config.width, config.height, config.stride, config.format);
        }
        g_width.store(config.width);
        g_height.store(config.height);
        g_stride.store(config.stride);
        g_format.store(config.format);
        if (config.width == CAP_WIDTH && config.height == CAP_HEIGHT) {
            EncodeFrame(static_cast<const uint8_t *>(addr), config.width, config.height, config.width * 4);
        }
        OH_NativeBuffer_Unmap(buffer);
    }
    if (g_capFrames.load() == 0) {
        g_startNs.store(NowNs());
    }
    g_capFrames.fetch_add(1);
    g_lastNs.store(NowNs());
    OH_AVScreenCapture_ReleaseVideoBuffer(capture);
}

bool StartEncoder()
{
    x264_param_t param;
    x264_param_default_preset(&param, "ultrafast", "zerolatency");
    param.i_width = g_profile.width;
    param.i_height = g_profile.height;
    param.i_fps_num = g_profile.fps;
    param.i_fps_den = 1;
    param.rc.i_rc_method = X264_RC_ABR;
    param.rc.i_bitrate = g_profile.bitrate / 1000;
    param.i_keyint_max = g_profile.fps;
    param.b_annexb = 1;
    param.b_vfr_input = 0;
    param.i_threads = 2;
    param.i_log_level = X264_LOG_NONE;
    x264_param_apply_profile(&param, "baseline");
    g_encoder = x264_encoder_open(&param);
    if (g_encoder == nullptr) {
        g_encError.store(-1);
        return false;
    }
    if (x264_picture_alloc(&g_pic, X264_CSP_I420, g_profile.width, g_profile.height) < 0) {
        g_encError.store(-2);
        return false;
    }
    OH_LOG_INFO(LOG_APP, "x264 encoder started %{public}dx%{public}d", g_profile.width, g_profile.height);
    return true;
}

void StopEncoder()
{
    StopServer();
    if (g_encoder != nullptr) {
        x264_encoder_close(g_encoder);
        g_encoder = nullptr;
    }
    x264_picture_clean(&g_pic);
    if (g_outFile != nullptr) {
        fclose(g_outFile);
        g_outFile = nullptr;
    }
}

napi_value Start(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value out = nullptr;
    char base[512] = {0};
    size_t len = 0;
    if (argc >= 1) {
        napi_get_value_string_utf8(env, args[0], base, sizeof(base), &len);
    }
    if (len == 0) {
        snprintf(base, sizeof(base), "/data/local/tmp");
    }
    char profileText[64] = {0};
    size_t profileLen = 0;
    if (argc >= 2) {
        napi_get_value_string_utf8(env, args[1], profileText, sizeof(profileText), &profileLen);
    }
    EncoderProfile requested = g_profile;
    if (!ParseProfile(std::string(profileText, profileLen), requested)) {
        OH_LOG_ERROR(LOG_APP, "invalid profile %{public}s", profileText);
        napi_create_int32(env, -3, &out);
        return out;
    }
    g_profile = requested;
    OH_LOG_INFO(LOG_APP, "profile %{public}dx%{public}d fps=%{public}d bitrate=%{public}d",
        g_profile.width, g_profile.height, g_profile.fps, g_profile.bitrate);
    g_basePath = std::string(base);
    g_outPath = g_basePath + "/cap.h264";
    g_outFile = fopen(g_outPath.c_str(), "wb");

    if (g_running.load()) {
        napi_create_int32(env, 0, &out);
        return out;
    }
    g_error.store(0);
    g_encError.store(0);
    g_capFrames.store(0);
    g_encFrames.store(0);
    g_encBytes.store(0);
    g_checksum.store(0);
    g_startNs.store(0);
    g_lastNs.store(0);

    if (!StartEncoder()) {
        napi_create_int32(env, g_encError.load(), &out);
        return out;
    }
    if (!StartServer(g_port)) {
        OH_LOG_ERROR(LOG_APP, "tcp server start failed");
    }

    OH_AVScreenCapture *capture = OH_AVScreenCapture_Create();
    if (capture == nullptr) {
        StopEncoder();
        napi_create_int32(env, -1, &out);
        return out;
    }
    OH_AVScreenCaptureCallback callback {};
    callback.onError = OnCaptureError;
    callback.onAudioBufferAvailable = OnCaptureAudio;
    callback.onVideoBufferAvailable = OnCaptureVideo;
    OH_AVScreenCapture_SetCallback(capture, callback);
    OH_AVScreenCapture_SetMicrophoneEnabled(capture, false);

    OH_AVScreenCaptureConfig config {};
    config.captureMode = OH_CAPTURE_HOME_SCREEN;
    config.dataType = OH_ORIGINAL_STREAM;
    config.audioInfo.micCapInfo.audioSampleRate = 48000;
    config.audioInfo.micCapInfo.audioChannels = 2;
    config.audioInfo.micCapInfo.audioSource = OH_SOURCE_DEFAULT;
    config.audioInfo.innerCapInfo.audioSampleRate = 48000;
    config.audioInfo.innerCapInfo.audioChannels = 2;
    config.audioInfo.innerCapInfo.audioSource = OH_SOURCE_DEFAULT;
    config.videoInfo.videoCapInfo.displayId = 0;
    config.videoInfo.videoCapInfo.missionIDs = nullptr;
    config.videoInfo.videoCapInfo.missionIDsLen = 0;
    config.videoInfo.videoCapInfo.videoFrameWidth = CAP_WIDTH;
    config.videoInfo.videoCapInfo.videoFrameHeight = CAP_HEIGHT;
    config.videoInfo.videoCapInfo.videoSource = OH_VIDEO_SOURCE_SURFACE_RGBA;
    config.videoInfo.videoEncInfo.videoCodec = OH_H264;
    config.videoInfo.videoEncInfo.videoBitrate = g_profile.bitrate;
    config.videoInfo.videoEncInfo.videoFrameRate = g_profile.fps;

    int32_t ret = OH_AVScreenCapture_Init(capture, config);
    OH_LOG_INFO(LOG_APP, "capture init ret=%{public}d", ret);
    if (ret != AV_SCREEN_CAPTURE_ERR_OK) {
        g_error.store(ret);
        OH_AVScreenCapture_Release(capture);
        StopEncoder();
        napi_create_int32(env, ret, &out);
        return out;
    }
    g_capture = capture;
    g_running.store(true);
    ret = OH_AVScreenCapture_StartScreenCapture(capture);
    OH_LOG_INFO(LOG_APP, "capture start ret=%{public}d", ret);
    if (ret != AV_SCREEN_CAPTURE_ERR_OK) {
        g_running.store(false);
        g_error.store(ret);
        OH_AVScreenCapture_Release(capture);
        g_capture = nullptr;
        StopEncoder();
        napi_create_int32(env, ret, &out);
        return out;
    }
    napi_create_int32(env, 0, &out);
    return out;
}

napi_value Stop(napi_env env, napi_callback_info info)
{
    (void)info;
    g_running.store(false);
    if (g_capture != nullptr) {
        OH_AVScreenCapture_StopScreenCapture(g_capture);
        OH_AVScreenCapture_Release(g_capture);
        g_capture = nullptr;
    }
    StopServer();
    StopEncoder();
    napi_value undef = nullptr;
    napi_get_undefined(env, &undef);
    return undef;
}

napi_value Stats(napi_env env, napi_callback_info info)
{
    (void)info;
    int frames = g_capFrames.load();
    int64_t startNs = g_startNs.load();
    int64_t lastNs = g_lastNs.load();
    double fps = 0.0;
    double elapsedMs = 0.0;
    if (startNs > 0 && lastNs > startNs) {
        elapsedMs = static_cast<double>(lastNs - startNs) / 1000000.0;
        if (elapsedMs > 0) {
            fps = static_cast<double>(frames) * 1000.0 / elapsedMs;
        }
    }
    std::ostringstream oss;
    oss << "{\"frames\":" << frames
        << ",\"fps\":" << fps
        << ",\"elapsedMs\":" << elapsedMs
        << ",\"width\":" << g_width.load()
        << ",\"height\":" << g_height.load()
        << ",\"stride\":" << g_stride.load()
        << ",\"format\":" << g_format.load()
        << ",\"checksum\":" << g_checksum.load()
        << ",\"encWidth\":" << g_profile.width
        << ",\"encHeight\":" << g_profile.height
        << ",\"encBitrate\":" << g_profile.bitrate
        << ",\"encFrames\":" << g_encFrames.load()
        << ",\"encBytes\":" << g_encBytes.load()
        << ",\"encError\":" << g_encError.load()
        << ",\"out\":\"" << g_outPath << "\""
        << ",\"port\":" << g_port
        << ",\"error\":" << g_error.load()
        << ",\"running\":" << (g_running.load() ? 1 : 0)
        << "}";
    std::string json = oss.str();
    napi_value out = nullptr;
    napi_create_string_utf8(env, json.c_str(), NAPI_AUTO_LENGTH, &out);
    return out;
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"start", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stop", nullptr, Stop, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stats", nullptr, Stats, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

napi_module g_module = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "screencap",
    .nm_priv = nullptr,
    .reserved = {0},
};
} // namespace

extern "C" __attribute__((constructor)) void RegisterScreenCapModule(void)
{
    napi_module_register(&g_module);
}




