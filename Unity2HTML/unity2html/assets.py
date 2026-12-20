from pathlib import Path
EXTENSIONS = {
 "textures": {".png",".jpg",".jpeg",".tga",".bmp",".webp",".ktx",".ktx2",".astc",".dds"},
 "audio": {".wav",".mp3",".ogg",".aiff",".flac",".m4a",".bank",".fsb"},
 "models": {".fbx",".obj",".dae",".gltf",".glb",".blend"},
 "animations": {".anim",".controller",".overridecontroller"},
 "shaders": {".shader",".compute",".cginc",".hlsl",".glsl"},
 "unity_serialized": {".assets",".resource",".bundle",".manifest"},
}
def inventory(root: Path) -> dict:
    result = {key: [] for key in EXTENSIONS}
    for path in root.rglob("*"):
        if path.is_file():
            ext = path.suffix.lower()
            for category, allowed in EXTENSIONS.items():
                if ext in allowed:
                    result[category].append(path.relative_to(root).as_posix())
    return result
