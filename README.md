# Arc Studio

index.html をブラウザで開く。外部ライブラリやサーバーは不要。6秒で先頭に戻る。ループ境界の形状は連続しない。

## C++17 への組み込み

arc.hpp のみをコピーする。時刻は0〜6秒、座標は左上原点で1200×675。描画先に合わせて座標と線幅を拡大縮小する。

```cpp
arc::Params p;
p.seed = 42;
arc::sample(0.4f, p, [](arc::Stroke s) {
    // (x,y) から (u,v) に width 幅、alpha 不透明度で加算描画
});
```

JSON の points[0] が x,y、points[1] が u,v。power (0.1〜2)、jitter (0〜3)、count (整数0〜650)、burst (0〜2)、seed は Params に、seconds は sample の第1引数に渡す。「読込」で JSON を開くと保存時刻で停止する。

layer 0 は中心線、1 は電光、2 は連続火花、3 は球殻の火花。電光は24 Hzで更新。火花は粒子ごとの発生時刻と初速から重力下の位置を求める。hue、glow、shock、端点の放射状グラデーション、ぼかしの加算は描画側で実装する。template.html の draw を参照。

## 開発

- g++ -std=c++17 test.cpp -o /tmp/arc-test && /tmp/arc-test
- Zig 0.13.0 と Python 3 を用意し sh build.sh で template.html と C++ から index.html を再生成する。

## 調整した値をアプリに反映する

停止して「C++ 出力」を押し、ダウンロードした arc_preset.hpp と arc.hpp をインクルードパスに置く。

```cpp
#include "arc_preset.hpp"
template<class Renderer>
void renderBeam(float timelineSeconds, Renderer& renderer) {
    arc::sample(timelineSeconds, arc_preset::params, [&](arc::Stroke s) {
        renderer.addStroke(s, arc_preset::hue);
    });
    renderer.applyGlow(arc_preset::glow);
}
```

renderer はホスト側で用意する。保存フレームを確認するには timelineSeconds に arc_preset::seconds を渡す。電光が激しく点滅するので光刺激に敏感な場合は再生に注意。

![操作画面](preview.png)

## 移植時の検証

Chromium、Python Playwright、g++ のある Linux で python3 verify.py を実行すると、ブラウザから出力したプリセットをコンパイルし、3時点で全線分のデータをバイト単位で照合する。描画後のピクセルは比較しない。

## 着弾の比較

時刻 0.41 秒で停止し、球殻の火花と衝撃波の歪みをそれぞれ 0〜2 で切り替える。旧 JSON の両項目は 0 で読み込む。球殻の量はフラッシュにも連動する。1 秒ごとに新しい球殻が生まれる。

- [球面投影のノート](https://github.com/lagmajin/rendering-notes/blob/main/optics/firework-shell.md) に基づき、単位円内の一様乱数を球面へ変換する。g++ -std=c++17 shell_test.cpp -o /tmp/shell-test && /tmp/shell-test で分布を確認できる。
- [衝撃波のノート](https://github.com/lagmajin/rendering-notes/blob/main/optics/blast-ring.md) の位相勾配を合成後の画面に適用する。C++ 側では描画後に別テクスチャから読み出す。秒の小数部を a、着弾点からの距離を r として u=(r−30−440a)/15。半径方向の読み出し位置を 26 × shock × (1−a)² × u × exp(−u²) px ずらす。中心は変更しない。Web 版は最近傍補間。最大変位が半画素に満たないとき処理を省く。
- 線分以外の光輪、レンズフレア、背景、画面の歪みは template.html の描画例を参照。C++ ヘッダーは計算と設定を提供する。
