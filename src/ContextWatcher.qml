import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: watcher

    property string detectedMode: "casual"     // "casual" | "focus" | "gaming"
    property string modeOverride: "auto"       // "auto" | "casual" | "focus" | "gaming"
    readonly property string effectiveMode: modeOverride === "auto" ? detectedMode : modeOverride

    property string activityReason: "desktop"
    property string backend: "url_bridge"
    property bool musicPlaying: false
    property string musicTitle: ""
    property int workspaceId: 1

    property real monitorWidth: 1920
    property real monitorHeight: 1080
    property var activeWindow: ({})
    property var windows: []

    signal contextChanged(string mode, bool music)
    signal windowsUpdated()

    readonly property string daemonPath: {
        var u = Qt.resolvedUrl("scripts/context_daemon.py").toString();
        return u.startsWith("file://") ? u.slice(7) : u;
    }

    Process {
        id: daemonProc
        command: ["python3", "-u", watcher.daemonPath]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                var trimmed = line.trim();
                if (!trimmed) return;
                try {
                    var data = JSON.parse(trimmed);
                    var prevMode = watcher.effectiveMode;
                    var prevMusic = watcher.musicPlaying;

                    if (data.mode) watcher.detectedMode = data.mode;
                    if (data.reason !== undefined) watcher.activityReason = data.reason;
                    if (data.backend !== undefined) watcher.backend = data.backend;
                    if (data.music !== undefined) watcher.musicPlaying = !!data.music;
                    if (data.music_title !== undefined) watcher.musicTitle = data.music_title;
                    if (data.workspace !== undefined) watcher.workspaceId = data.workspace;

                    if (data.monitor) {
                        if (data.monitor.w > 0) watcher.monitorWidth = data.monitor.w;
                        if (data.monitor.h > 0) watcher.monitorHeight = data.monitor.h;
                    }
                    if (data.active_window) watcher.activeWindow = data.active_window;
                    if (Array.isArray(data.windows)) watcher.windows = data.windows;

                    watcher.windowsUpdated();
                    if (prevMode !== watcher.effectiveMode || prevMusic !== watcher.musicPlaying) {
                        watcher.contextChanged(watcher.effectiveMode, watcher.musicPlaying);
                    }
                } catch (e) {
                    // Ignore partial or malformed lines
                }
            }
        }

        onExited: function(code, status) {
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        interval: 2000
        repeat: false
        onTriggered: daemonProc.running = true
    }
}
