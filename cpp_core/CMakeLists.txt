cmake_minimum_required(VERSION 3.15)
project(landscape_engine VERSION 1.0.0 LANGUAGES CXX C)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# Headers
include_directories(include)

# Shared Library (for Flutter dart:ffi and Android JNI/NDK)
add_library(landscape_engine SHARED
    src/landscape_engine.cpp
    src/landscape_engine_c.cpp
)

set_target_properties(landscape_engine PROPERTIES
    PUBLIC_HEADER "include/landscape_engine_c.h;include/landscape_engine.hpp"
    OUTPUT_NAME "landscape_engine"
)

# Static Library
add_library(landscape_engine_static STATIC
    src/landscape_engine.cpp
    src/landscape_engine_c.cpp
)

# Test Executables
add_executable(test_engine tests/test_engine.cpp)
target_link_libraries(test_engine PRIVATE landscape_engine_static)

add_executable(test_comprehensive tests/test_comprehensive.cpp)
target_link_libraries(test_comprehensive PRIVATE landscape_engine_static)

