cmake_minimum_required(VERSION 3.18.1)

project(pow_engine)

add_library(pow_engine SHARED
    pow_engine.cpp
)

# Use standard C++17
set_target_properties(pow_engine PROPERTIES
    CXX_STANDARD 17
    CXX_STANDARD_REQUIRED ON
)
