cmake_minimum_required(VERSION 3.16)
project(denial_qjs LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)

if(NOT QUICKJS_NG_SRC)
  message(FATAL_ERROR "QUICKJS_NG_SRC must point to the quickjs-ng source tree")
endif()

set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(QJS_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
set(QJS_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(QJS_BUILD_LIBC OFF CACHE BOOL "" FORCE)

add_subdirectory("${QUICKJS_NG_SRC}" "${CMAKE_CURRENT_BINARY_DIR}/quickjs-ng" EXCLUDE_FROM_ALL)
set_target_properties(qjs PROPERTIES POSITION_INDEPENDENT_CODE ON)

add_library(denial_qjs SHARED denial_qjs.c)
target_include_directories(denial_qjs PRIVATE "${QUICKJS_NG_SRC}")
target_link_libraries(denial_qjs PRIVATE qjs m pthread)
target_compile_options(denial_qjs PRIVATE -O2 -Wall -Wextra -fvisibility=hidden)
set_target_properties(denial_qjs PROPERTIES OUTPUT_NAME "denial_qjs")
