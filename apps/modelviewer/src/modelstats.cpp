/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "modelstats.h"

#include <QFile>
#include <QMutex>

#include <dlfcn.h>

using namespace Qt::StringLiterals;

namespace
{
// The start of assimp's public structures (include/assimp/scene.h, mesh.h,
// anim.h). These first fields have kept their places from assimp 3 to 6.
struct AiScene {
    unsigned int mFlags;
    void *mRootNode;
    unsigned int mNumMeshes;
    struct AiMesh **mMeshes;
    unsigned int mNumMaterials;
    void **mMaterials;
    unsigned int mNumAnimations;
    struct AiAnimation **mAnimations;
};
struct AiMesh {
    unsigned int mPrimitiveTypes;
    unsigned int mNumVertices;
    unsigned int mNumFaces;
};
struct AiString {
    quint32 length;
    char data[1024];
};
struct AiAnimation {
    AiString mName;
    double mDuration;
    double mTicksPerSecond;
};

// aiPostProcessSteps: faces as triangles, shared corners once, one kind of
// primitive per mesh, no materials nobody uses (OBJ's default one)
constexpr unsigned int kJoinIdenticalVertices = 0x2;
constexpr unsigned int kTriangulate = 0x8;
constexpr unsigned int kRemoveRedundantMaterials = 0x1000;
constexpr unsigned int kSortByPType = 0x8000;
constexpr unsigned int kTriangle = 0x4;

struct Assimp {
    using Import = const AiScene *(*)(const char *, unsigned int);
    using Release = void (*)(const AiScene *);
    using Error = const char *(*)();
    using Version = unsigned int (*)();
    Import import = nullptr;
    Release release = nullptr;
    Error error = nullptr;

    Assimp()
    {
        for (const char *name : {"libassimp.so.6", "libassimp.so.5", "libassimp.so"}) {
            void *lib = dlopen(name, RTLD_NOW | RTLD_LOCAL);
            if (!lib) continue;
            import = reinterpret_cast<Import>(dlsym(lib, "aiImportFile"));
            release = reinterpret_cast<Release>(dlsym(lib, "aiReleaseImport"));
            error = reinterpret_cast<Error>(dlsym(lib, "aiGetErrorString"));
            // the structures above were checked for assimp 5 and 6 only
            const auto major = reinterpret_cast<Version>(dlsym(lib, "aiGetVersionMajor"));
            if (import && release && error && major && (major() == 5 || major() == 6)) return;
            dlclose(lib);
            import = nullptr;
        }
    }
    bool ok() const { return import != nullptr; }
};

Assimp &assimp()
{
    static Assimp a;
    return a;
}
// the error text of assimp is global: one import at a time
QMutex importLock;
}

bool ModelStats::available()
{
    return assimp().ok();
}

ModelStats ModelStats::read(const QString &path)
{
    ModelStats s;
    if (!assimp().ok()) {
        s.error = u"assimp library not found"_s;
        return s;
    }
    QMutexLocker lock(&importLock);
    const AiScene *scene = assimp().import(QFile::encodeName(path).constData(),
                                           kTriangulate | kJoinIdenticalVertices | kSortByPType | kRemoveRedundantMaterials);
    if (!scene) {
        s.error = QString::fromUtf8(assimp().error());
        return s;
    }
    s.ok = true;
    s.meshes = int(scene->mNumMeshes);
    s.materials = int(scene->mNumMaterials);
    for (unsigned int i = 0; i < scene->mNumMeshes; ++i) {
        const AiMesh *m = scene->mMeshes[i];
        if (!m) continue;
        s.vertices += int(m->mNumVertices);
        if (m->mPrimitiveTypes & kTriangle) s.triangles += int(m->mNumFaces);
    }
    for (unsigned int i = 0; i < scene->mNumAnimations; ++i) {
        const AiAnimation *a = scene->mAnimations[i];
        if (!a) continue;
        Animation out;
        out.name = QString::fromUtf8(a->mName.data, int(qMin<quint32>(a->mName.length, 1023)));
        const double tps = a->mTicksPerSecond > 0 ? a->mTicksPerSecond : 25.0;
        out.seconds = a->mDuration / tps;
        s.animations << out;
    }
    assimp().release(scene);
    return s;
}
