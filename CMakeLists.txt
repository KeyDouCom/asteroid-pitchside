cmake_minimum_required(VERSION 3.10)
project(asteroid-football VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 14)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Gui Qml Quick Network Sql)
find_package(AsteroidApp REQUIRED)

add_executable(asteroid-football
    src/main.cpp
    src/httpfetcher.h
    src/resources.qrc
)

target_link_libraries(asteroid-football
    PRIVATE
    AsteroidApp
    Qt5::Core
    Qt5::Gui
    Qt5::Qml
    Qt5::Quick
    Qt5::Sql
    curl
    pthread
)
