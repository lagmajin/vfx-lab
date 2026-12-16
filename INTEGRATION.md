# C++17 アプリで炎・煙・粒子を重ねる

HDR を有効にして「C++ 出力」で保存した arc_preset.hpp を使う。依存する scene.hpp、plume.hpp、projection.hpp、hdr.hpp、arc.hpp を同じインクルードパスに置く。GPU、WebAssembly、外部ライブラリは不要。付属のサンプルパックでは presets/bonfire など一つを -I で選ぶ。

```cpp
#include "arc_preset.hpp"
#include <memory>

auto player = std::make_unique<arc::Player>();

// background と output は 1200 × 675 の行優先、リニア RGB。
bool drawFrame(float seconds, const arc::hdr::RGB* background, arc::hdr::RGB* output) {
    return player->linear(arc_preset::scene, seconds,
        [&](int x, int y, arc::hdr::RGB light, float transmission) {
            int i = y * arc::Player::width + x;
            output[i] = light + background[i] * transmission;
        });
}
```

- 入力時刻は 0〜6 秒。範囲外と NaN では linear は false を返し、書き込みを行わない。複数のタイムラインを並列に動かす場合はそれぞれに Player を用意する。1 フレームごとの生成は避ける。
- light は前後の粒子・ブルーム・煙の色を含む露出前の光。1 を超えうる。transmission は煙を透過する背景の割合。背景と合成してから露出とトーンマッピングを掛ける。アプリ側でもブルームを掛けると二重に効く。
- PNG 相当の出力には player->rgba(arc_preset::scene, seconds) を使う。上から順に 1 行 4800 バイト、ストレート RGBA8。無効時刻では nullptr。ポインターは同一インスタンスの次の描画まで有効。アルファには発光も含むため、煙の遮光率とは異なる。
- 編集する場合は auto scene = arc_preset::scene; でコピーし、scene.gas.wind、scene.gas.pressure、scene.front.timing.start などを変更する。設定値はエディターの範囲内で使う。プレイヤーはシーンの数値の妥当性までは検査しない。

## サンプルパックでの比較

リポジトリのルートで python3 package_cpp.py を実行すると arc-cpp.zip が生成される。生成には Playwright と Chromium が必要。展開して arc-kit に移動し、以下を実行する。

```sh
g++ -std=c++17 -O3 -ffp-contract=off -I. -Ipresets/bonfire composite.cpp -o composite
./composite > comparison.ppm
```

左はトーンマッピング済みの背景に RGBA8 を重ねた場合。右はリニア合成してからトーンマッピングした場合。ほかのシーンは -I の末尾を blue、burst、smoke、river、discharge に変更する。対応する scene.json はブラウザで再編集できる。
