cmake_minimum_required(VERSION 3.5.0)
project(screencap)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)
include_directories(${CMAKE_CURRENT_SOURCE_DIR}/third_party/x264)

add_library(screencap SHARED src/screencap.cpp)

target_link_libraries(screencap PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/third_party/x264/libx264.a
    ace_napi.z
    hilog_ndk.z
    native_avscreen_capture
    native_media_avmuxer
    native_media_core
    native_media_codecbase
    native_buffer
    m
    pthread
)
