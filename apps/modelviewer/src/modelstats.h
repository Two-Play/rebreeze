/*
    The numbers of a 3D file for the info pane: vertices, triangles,
    meshes, materials and the animations with their length.

    Qt Quick 3D's RuntimeLoader shows the model but tells nothing about it,
    and the headers of Qt Quick 3D and assimp are not needed to build the
    viewer: the counts come from the assimp library itself, the one the
    RuntimeLoader uses, loaded when needed (dlopen) through its plain C
    interface. Without the library the info pane shows the file facts only.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QList>
#include <QString>

struct ModelStats {
    struct Animation {
        QString name;
        double seconds = 0;
    };
    bool ok = false;
    QString error;
    int vertices = 0;
    int triangles = 0;
    int meshes = 0;
    int materials = 0;
    QList<Animation> animations;

    // reads the file (slow for large models: call it off the GUI thread)
    static ModelStats read(const QString &path);
    // the library could be loaded
    static bool available();
};
