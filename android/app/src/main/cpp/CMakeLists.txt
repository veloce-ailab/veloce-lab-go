cmake_minimum_required(VERSION 3.22.1)
project(veloce_pty C)

add_library(veloce_pty SHARED pty_bridge.c)
find_library(log-lib log)
target_link_libraries(veloce_pty ${log-lib})
