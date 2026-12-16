set -eu
${ZIG:-zig} c++ -std=c++17 -target wasm32-freestanding -nostdlib -fno-exceptions -fno-rtti -O3 -Wl,--no-entry -Wl,--export=data -Wl,--export=frame -Wl,--export=accumulate -Wl,--export=gas -Wl,--export=envelope -Wl,--export=resolve -Wl,--export=resetLight -Wl,--export-memory bridge.cpp -o arc.wasm
python3 -c 'import base64;print(open("template.html").read().replace("WASM_BYTES",base64.b64encode(open("arc.wasm","rb").read()).decode()))' > index.html
