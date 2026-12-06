/*
    What the remote desktop page has to know about this computer and
    KDE's remote desktop module finds out with KPipeWire: whether H.264
    video can be encoded (KRdp sends the screen only as H.264). Same
    rule as KPipeWire's suggestedEncoders(): FFmpeg's libx264 or
    libopenh264 encoder, or a VA-API device that encodes H.264 together
    with FFmpeg's h264_vaapi. FFmpeg and libva are only loaded for the
    check (dlopen), nothing is linked. Runs in a thread; h264Support is
    Unknown until it is done.

    Also the data a mobile broadband modem has moved (the cellular
    module's "Data usage" in its own way): bytes of the modem's network
    interface since it came up (from the kernel), and ModemManager's
    counters of its bearers (this connection and all connections since
    the modem was enabled). Only read.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QStringList>

class NetProbe : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int h264Support READ h264Support NOTIFY h264Changed)
    // the encoders found ("libx264", "libopenh264", "h264_vaapi")
    Q_PROPERTY(QStringList h264Encoders READ h264Encoders NOTIFY h264Changed)
public:
    enum Support { Unknown = 0, Supported = 1, Unsupported = 2 };
    Q_ENUM(Support)

    explicit NetProbe(QObject *parent = nullptr);

    int h264Support() const { return m_h264; }
    QStringList h264Encoders() const { return m_encoders; }

    // checks again (after installing codecs)
    Q_INVOKABLE void probeH264();

    // one entry per modem NetworkManager knows: {iface, modem (ModemManager
    // path), rx, tx (bytes of the interface, -1 unknown), duration,
    // totalRx, totalTx, totalDuration (ModemManager's bearer counters,
    // seconds; -1 unknown)}
    Q_INVOKABLE QVariantList mobileDataUsage() const;

Q_SIGNALS:
    void h264Changed();

private:
    int m_h264 = Unknown;
    bool m_running = false;
    QStringList m_encoders;
};
