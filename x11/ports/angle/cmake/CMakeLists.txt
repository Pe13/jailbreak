# ANGLE for iOS without GN, depot_tools or Xcode: OpenGL ES on Metal, as the two plain dylibs
# libGLESv2.dylib (all of ANGLE) and libEGL.angle.dylib (entry points that load it).
#
# The targets, defines and frameworks follow ../BUILD.gn (libGLESv2, libEGL and what they
# depend on) with angle_enable_metal and nothing else; the file lists come from ANGLE's own
# .gni files (gni_sources.py). Metal's internal shaders stay MSL source text in the library,
# compiled on the device, as in every iOS build of ANGLE. GN builds also use Abseil's hash
# maps; they made no difference in a draw-call benchmark on the iPad, so they are left out.
cmake_minimum_required(VERSION 3.20)
project(angle C CXX OBJCXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(CMAKE_OBJCXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(ANGLE_COMMIT "unknown" CACHE STRING "Commit shown in the version strings")
set(ANGLE_COMMIT_POSITION 0 CACHE STRING "Its number, the last part of the version (2.1.N)")
get_filename_component(ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(GEN "${CMAKE_CURRENT_BINARY_DIR}/gen")
find_program(PYTHON3 python3 REQUIRED)
execute_process(COMMAND "${PYTHON3}" -I "${CMAKE_CURRENT_SOURCE_DIR}/gni_sources.py" "${ROOT}" "${ANGLE_COMMIT}" "${ANGLE_COMMIT_POSITION}" "${GEN}"
  COMMAND_ERROR_IS_FATAL ANY)
include("${GEN}/sources.cmake")

function(angle_sources out)
  set(files ${ARGN})
  list(FILTER files INCLUDE REGEX "\\.(c|cc|cpp|mm)$")
  list(REMOVE_DUPLICATES files)
  list(TRANSFORM files PREPEND "${ROOT}/")
  set(${out} ${files} PARENT_SCOPE)
endfunction()

add_compile_options(-w $<$<COMPILE_LANGUAGE:CXX,OBJCXX>:-fno-exceptions> $<$<COMPILE_LANGUAGE:CXX,OBJCXX>:-fno-rtti>
  $<$<COMPILE_LANGUAGE:OBJCXX>:-fno-objc-arc>)
add_compile_definitions(
  ANGLE_ENABLE_ESSL ANGLE_ENABLE_GLSL ANGLE_ENABLE_METAL
  ANGLE_ENABLE_SHARE_CONTEXT_LOCK=1 ANGLE_ENABLE_CONTEXT_MUTEX=1
  ANGLE_OUTSIDE_WEBKIT ANGLE_CAPTURE_ENABLED=0 EGL_NO_X11)
include_directories("${ROOT}/include" "${ROOT}/src" "${ROOT}/src/common/base" "${ROOT}/src/common/third_party/xxhash/src"
  "${CMAKE_CURRENT_SOURCE_DIR}/zlib" "${GEN}")

# --- libGLESv2: the whole of ANGLE ------------------------------------------------------------
angle_sources(core
  ${xxhash_sources} ${libangle_common_sources} ${libangle_common_shader_state_sources}
  ${libangle_image_util_sources} ${libangle_gpu_info_util_sources} ${libangle_gpu_info_util_ios_sources}
  ${angle_preprocessor_sources} ${angle_translator_sources}
  ${angle_translator_essl_symbol_table_sources} ${angle_translator_essl_sources}
  ${angle_translator_glsl_base_sources} ${angle_translator_glsl_and_vulkan_base_sources}
  ${angle_translator_glsl_sources} ${angle_translator_glsl_apple_sources} ${angle_translator_lib_msl_sources}
  ${libangle_sources} ${libangle_mac_sources} ${metal_backend_sources}
  src/libANGLE/renderer/driver_utils_ios.mm src/common/angle_version_info.cpp
  src/libANGLE/capture/FrameCapture_mock.cpp src/libANGLE/capture/serialize_mock.cpp)
add_library(angle_core OBJECT ${core} zlib/compression_utils_portable.cc)
target_compile_definitions(angle_core PRIVATE LIBANGLE_IMPLEMENTATION GL_GLES_PROTOTYPES=0 EGL_EGL_PROTOTYPES=0
  ANGLE_PLATFORM_EXPORT=)

angle_sources(gles ${libglesv2_entry_point_sources} ${libglesv2_sources})
add_library(GLESv2 SHARED ${gles} $<TARGET_OBJECTS:angle_core>)
target_compile_definitions(GLESv2 PRIVATE LIBGLESV2_IMPLEMENTATION
  GL_GLES_PROTOTYPES=1 EGL_EGL_PROTOTYPES=1 GL_GLEXT_PROTOTYPES EGL_EGLEXT_PROTOTYPES
  "GL_APICALL=__attribute__((visibility(\"default\")))" "GL_API=__attribute__((visibility(\"default\")))")
target_link_libraries(GLESv2 PRIVATE z "-framework Foundation" "-framework CoreFoundation" "-framework CoreGraphics"
  "-framework IOSurface" "-framework QuartzCore" "-weak_framework Metal")

# --- libEGL: loads libGLESv2.dylib and forwards to it (patch 0002) ----------------------------
angle_sources(egl ${libegl_sources} src/libEGL/egl_loader_autogen.cpp
  ${xxhash_sources} ${libangle_common_sources})
add_library(EGL SHARED ${egl})
target_compile_definitions(EGL PRIVATE LIBEGL_IMPLEMENTATION ANGLE_USE_EGL_LOADER
  GL_GLES_PROTOTYPES=1 EGL_EGL_PROTOTYPES=1 GL_GLEXT_PROTOTYPES EGL_EGLEXT_PROTOTYPES
  "EGLAPI=__attribute__((visibility(\"default\")))"
  "ANGLE_DISPATCH_LIBRARY=\"libGLESv2.dylib\"" "ANGLE_EGL_LIBRARY_NAME=\"libEGL\"" "ANGLE_GLESV2_LIBRARY_NAME=\"libGLESv2\"")
target_link_libraries(EGL PRIVATE "-framework Foundation" "-framework CoreFoundation" "-weak_framework Metal")
set_target_properties(EGL PROPERTIES OUTPUT_NAME EGL.angle)

set_target_properties(GLESv2 EGL PROPERTIES LINKER_LANGUAGE CXX LINK_FLAGS "-Wl,-dead_strip")
install(TARGETS GLESv2 EGL LIBRARY DESTINATION lib/angle)
