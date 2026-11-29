cmake_minimum_required(VERSION 3.22.1)
project(qpdf_poc_bridge LANGUAGES CXX)

option(QPDF_POC_STUB "Build a same-app package-size baseline without qpdf" OFF)
if(QPDF_POC_STUB)
    add_library(qpdf_poc SHARED qpdf_poc_stub.cpp)
else()
    add_library(qpdf STATIC IMPORTED)
    set_target_properties(qpdf PROPERTIES
        IMPORTED_LOCATION "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../qpdf_android/build/qpdf-${ANDROID_ABI}/libqpdf/libqpdf.a"
        INTERFACE_INCLUDE_DIRECTORIES "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../qpdf_android/vendor/qpdf-12.4.2/include")
    add_library(qpdf_poc SHARED qpdf_poc.cpp)
    target_compile_features(qpdf_poc PRIVATE cxx_std_20)
    target_include_directories(qpdf_poc PRIVATE
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../qpdf_android/vendor/qpdf-12.4.2/include")
    target_link_libraries(qpdf_poc PRIVATE qpdf
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../qpdf_android/sysroot/${ANDROID_ABI}/lib/libjpeg.a"
        log z m dl)
endif()
