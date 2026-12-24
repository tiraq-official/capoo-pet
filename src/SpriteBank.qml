pragma Singleton
import QtQuick

QtObject {
    id: bank

    // Base relative path from src/ to assets/gifs/
    readonly property string gifBase: Qt.resolvedUrl("../assets/gifs/")

    // Each state maps to an array of { file, nativeFacing }
    // nativeFacing: -1 = faces LEFT natively, 1 = faces RIGHT natively, 0 = front/symmetric (no flip needed)
    readonly property var animations: ({
        "idle": [
            { file: "idle.gif",  nativeFacing: -1 },
            { file: "idle2.gif", nativeFacing: -1 }
        ],
        "walk": [
            { file: "walk.gif",  nativeFacing: -1 },
            { file: "walk2.gif", nativeFacing: -1 }
        ],
        "run": [
            { file: "running.gif", nativeFacing: -1 }
        ],
        "climb": [
            // Feet cling to RIGHT vertical border natively (wallSide: 1)
            { file: "climb.gif", nativeFacing: 1 }
        ],
        "grab": [
            { file: "grab.gif", nativeFacing: 0 }
        ],
        "fall": [
            { file: "fall.gif", nativeFacing: 0 }
        ],
        "dizzy": [
            { file: "dizzy.gif", nativeFacing: 0 }
        ],
        "study": [
            { file: "study.gif",  nativeFacing: 0 },
            { file: "study1.gif", nativeFacing: 0 }
        ],
        "sleep": [
            { file: "sleep1.gif", nativeFacing: 0 },
            { file: "sleep2.gif", nativeFacing: 0 }
        ],
        "peek": [
            // Peeks out from RIGHT edge natively (wallSide: 1)
            { file: "peek1.gif", nativeFacing: 1 }
        ],
        "vibe": [
            { file: "vibe1.gif", nativeFacing: 0 },
            { file: "vibe2.gif", nativeFacing: 0 }
        ],
        "dance": [
            { file: "dance1.gif", nativeFacing: 0 },
            { file: "dance2.gif", nativeFacing: 0 },
            { file: "dance3.gif", nativeFacing: 0 }
        ],
        "mischief": [
            { file: "mischief1.gif", nativeFacing: 0 },
            { file: "mischief2.gif", nativeFacing: 0 },
            { file: "mischief3.gif", nativeFacing: -1 },
            { file: "mischief4.gif", nativeFacing: 0 },
            { file: "mischief5.gif", nativeFacing: 0 },
            { file: "mischief6.gif", nativeFacing: 0 }
        ],
        "eat": [
            { file: "food.gif",  nativeFacing: 0 },
            { file: "food2.gif", nativeFacing: 0 },
            { file: "food3.gif", nativeFacing: 0 }
        ],
        "roll": [
            { file: "roll.gif",  nativeFacing: -1 },
            { file: "roll2.gif", nativeFacing: -1 }
        ],
        "annoyed": [
            { file: "annoyed.gif",  nativeFacing: -1 },
            { file: "annoyed2.gif", nativeFacing: 0 },
            { file: "annoyed3.gif", nativeFacing: 0 }
        ],
        "cheer": [
            { file: "cheer.gif",  nativeFacing: 0 },
            { file: "cheer2.gif", nativeFacing: 0 },
            { file: "cheer3.gif", nativeFacing: 0 },
            { file: "cheer4.gif", nativeFacing: 0 }
        ]
    })

    function pickVariant(stateName, lastFile) {
        var list = animations[stateName];
        if (!list || list.length === 0) {
            list = animations["idle"];
        }
        if (list.length === 1) {
            return {
                url: gifBase + list[0].file,
                file: list[0].file,
                nativeFacing: list[0].nativeFacing
            };
        }
        // Avoid repeating the exact same GIF back-to-back
        var chosen = list[Math.floor(Math.random() * list.length)];
        if (lastFile && chosen.file === lastFile) {
            var idx = (list.indexOf(chosen) + 1) % list.length;
            chosen = list[idx];
        }
        return {
            url: gifBase + chosen.file,
            file: chosen.file,
            nativeFacing: chosen.nativeFacing
        };
    }
}
