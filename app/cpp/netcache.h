#pragma once
#include <QtQml/QQmlApplicationEngine>
#include "rust/cxx.h"

// Gives QML's image loader a disk cache (album art) and sets app identity
// (Wayland app id, settings file location).
void install_disk_cache(QQmlApplicationEngine &engine, rust::Str dir);
void setup_app_identity();
// Real Aero glass: ask KWin to blur behind every top-level window of the app.
void enable_blur(QQmlApplicationEngine &engine);
void set_skin_roots(QQmlApplicationEngine &engine, rust::Str skin, rust::Str mono);
