import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "src"

ShellRoot {
    id: root

    property bool petVisible: true

    // Real-time Hyprland IPC + MPRIS context watcher
    ContextWatcher {
        id: watcher
    }

    // Full-screen transparent overlay (click-through everywhere except Capoo's sprite)
    PanelWindow {
        id: overlay
        visible: root.petVisible
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "capoo-pet"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        // Input mask: strictly Capoo's sprite box, or 0x0 (100% click-through) during Gaming mode
        mask: Region {
            item: petHitbox
        }

        PetPhysics {
            id: physics
            screenW: overlay.width > 0 ? overlay.width : watcher.monitorWidth
            screenH: overlay.height > 0 ? overlay.height : watcher.monitorHeight
            windows: watcher.windows
        }

        PetBrain {
            id: brain
            physics: physics
            watcher: watcher
        }

        // 60 FPS physics tick
        Timer {
            id: tickTimer
            interval: 16
            running: root.petVisible
            repeat: true
            property double lastTime: Date.now()
            onTriggered: {
                var now = Date.now();
                var dt = Math.min(0.05, Math.max(0.004, (now - lastTime) / 1000.0));
                lastTime = now;
                physics.step(dt);
            }
        }

        // Interactive hitbox & sprite container
        Item {
            id: petHitbox
            x: Math.round(physics.petX)
            y: Math.round(physics.petY)
            width: brain.clickThrough ? 0 : physics.petW
            height: brain.clickThrough ? 0 : physics.petH
        }

        // Visible sprite container (remains visible even when petHitbox is 0x0 in Gaming mode!)
        Item {
            id: spriteContainer
            x: Math.round(physics.petX)
            y: Math.round(physics.petY)
            width: physics.petW
            height: physics.petH
            opacity: watcher.effectiveMode === "gaming" ? 0.82 : (watcher.effectiveMode === "focus" ? 0.92 : 1.0)

            Behavior on opacity {
                NumberAnimation { duration: 250 }
            }

            // Outer rotator applies squash-and-stretch (anchored at feet) + screen-space rotation AFTER inner mirroring
            Item {
                id: spriteRotator
                anchors.fill: parent
                transform: [
                    Scale {
                        origin.x: spriteRotator.width / 2
                        origin.y: spriteRotator.height * 0.92
                        xScale: physics.spriteScaleX
                        yScale: physics.spriteScaleY
                    },
                    Rotation {
                        origin.x: spriteRotator.width / 2
                        origin.y: spriteRotator.height * 0.65
                        angle: physics.spriteAngle
                    }
                ]

                AnimatedImage {
                    id: capooSprite
                    anchors.fill: parent
                    source: brain.currentSource
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    playing: root.petVisible
                    cache: true

                    // Automatic mirroring:
                    // - Horizontal flip when facing differs from sprite's nativeFacing
                    // - Vertical flip when climbing downward
                    property bool flipH: {
                        if (brain.currentNativeFacing === 0) return false;
                        return (physics.facing !== brain.currentNativeFacing);
                    }
                    property bool flipV: {
                        return (brain.currentState === "climb" && physics.climbDir > 0);
                    }

                    transform: Scale {
                        origin.x: capooSprite.width / 2
                        origin.y: capooSprite.height / 2
                        xScale: capooSprite.flipH ? -1 : 1
                        yScale: capooSprite.flipV ? -1 : 1
                    }
                }
            }

            // Direct mouse interaction (zero UI: drag/toss + poke)
            MouseArea {
                id: petMouse
                anchors.fill: parent
                enabled: !brain.clickThrough
                acceptedButtons: Qt.LeftButton
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                property real pressScreenX: 0
                property real pressScreenY: 0
                property real grabOffsetX: 0
                property real grabOffsetY: 0
                property real lastX: 0
                property real lastY: 0
                property real velX: 0
                property real velY: 0
                property double lastMoveMs: 0
                property bool dragging: false

                onPressed: function(mouse) {
                    var pt = mapToItem(overlay.contentItem, mouse.x, mouse.y);
                    pressScreenX = pt.x;
                    pressScreenY = pt.y;
                    grabOffsetX = mouse.x;
                    grabOffsetY = mouse.y;
                    lastX = physics.petX;
                    lastY = physics.petY;
                    velX = 0;
                    velY = 0;
                    lastMoveMs = Date.now();
                    dragging = false;
                }

                onPositionChanged: function(mouse) {
                    if (!pressed) return;
                    var pt = mapToItem(overlay.contentItem, mouse.x, mouse.y);
                    if (!dragging) {
                        var dist = Math.hypot(pt.x - pressScreenX, pt.y - pressScreenY);
                        if (dist > 8) {
                            dragging = true;
                            brain.handleGrabStart();
                        } else {
                            return;
                        }
                    }
                    var nx = Math.max(0, Math.min(physics.screenW - physics.petW, pt.x - grabOffsetX));
                    var ny = Math.max(0, Math.min(physics.screenH - physics.petH, pt.y - grabOffsetY));
                    var now = Date.now();
                    var dt = Math.max(0.008, (now - lastMoveMs) / 1000.0);
                    velX = 0.65 * ((nx - lastX) / dt) + 0.35 * velX;
                    velY = 0.65 * ((ny - lastY) / dt) + 0.35 * velY;
                    lastX = nx;
                    lastY = ny;
                    lastMoveMs = now;
                    physics.petX = nx;
                    physics.petY = ny;
                }

                onReleased: function(mouse) {
                    if (dragging) {
                        dragging = false;
                        brain.handleGrabEnd(velX, velY);
                    } else {
                        brain.handlePoke();
                    }
                }
            }
        }
    }

    // Minimal CLI IPC handler (zero on-screen UI)
    IpcHandler {
        target: "capoo"

        function toggle(): string {
            root.petVisible = !root.petVisible;
            return root.petVisible ? "visible" : "hidden";
        }

        function focus(): string {
            watcher.modeOverride = (watcher.modeOverride === "focus") ? "auto" : "focus";
            brain.reactToContextChange();
            return "mode=" + watcher.effectiveMode + " (override=" + watcher.modeOverride + ")";
        }

        function mode(newMode: string): string {
            var m = newMode.toLowerCase();
            if (m !== "auto" && m !== "casual" && m !== "focus" && m !== "gaming") {
                return "error: use auto|casual|focus|gaming";
            }
            watcher.modeOverride = m;
            brain.reactToContextChange();
            return "mode=" + watcher.effectiveMode + " (override=" + watcher.modeOverride + ")";
        }

        function size(preset: string): string {
            var p = preset.toLowerCase();
            if (p === "tiny") physics.baseSize = 76;
            else if (p === "small") physics.baseSize = 92;
            else if (p === "medium") physics.baseSize = 116;
            else if (p === "large") physics.baseSize = 144;
            else {
                var num = parseInt(p, 10);
                if (!isNaN(num) && num >= 48 && num <= 240) physics.baseSize = num;
                else return "error: use tiny|small|medium|large|<48..240>";
            }
            return "size=" + physics.baseSize + "px";
        }

        function status(): string {
            return JSON.stringify({
                visible: root.petVisible,
                mode: watcher.effectiveMode,
                override: watcher.modeOverride,
                reason: watcher.activityReason,
                backend: watcher.backend,
                music: watcher.musicPlaying,
                musicTitle: watcher.musicTitle,
                state: brain.currentState,
                sprite: brain.currentFile,
                surface: physics.surface,
                size: physics.baseSize
            });
        }
    }
}
