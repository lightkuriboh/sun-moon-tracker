cmake_minimum_required(VERSION 3.15)
project(landscape_engine_android LANGUAGES CXX C)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CPP_CORE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../cpp_core)

include_directories(
    ${CPP_CORE_DIR}/include
)

add_library(landscape_engine SHARED
    ${CPP_CORE_DIR}/src/landscape_engine.cpp
    ${CPP_CORE_DIR}/src/landscape_engine_c.cpp
)

find_library(log-lib log)
target_link_libraries(landscape_engine ${log-lib})
