// SPDX-License-Identifier: GPL-3.0
#include "annotationcanvas.hpp"
#include <QQmlExtensionPlugin>
#include <QSaveFile>
#include <QImageWriter>
using namespace caelestia::shell::components;

class StudioCanvas : public AnnotationCanvas {
    Q_OBJECT
    QString path;
public:
    Q_INVOKABLE bool loadFrame(const QString &file) {
        QImage frame(file);
        if (frame.isNull()) return false;
        path = file;
        setBase(frame);
        return true;
    }
    Q_INVOKABLE bool flatten() const {
        if (path.isEmpty()) return false;
        QSaveFile out(path);
        if (!out.open(QIODevice::WriteOnly)) return false;
        QImageWriter writer(&out, "png");
        writer.setCompression(0);
        return writer.write(composite()) && out.commit();
    }
};
class SnipPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        qmlRegisterType<AnnotationDocument>(uri, 1, 0, "StudioDocument");
        qmlRegisterType<StudioCanvas>(uri, 1, 0, "StudioCanvas");
    }
};
#include "bridge.moc"
