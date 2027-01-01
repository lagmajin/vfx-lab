# Arc Studio

index.html をブラウザで開く。外部ライブラリやサーバーは不要。再生区間は先頭 1、2、6 秒から選べる。ループ境界の形状は連続しない。

## 使い始める

左上でシーンを選び、右のタブで炎と煙、奥の粒子 A、手前の粒子 B を調整する。Space で一時停止。左右キーは 1/60 秒の移動。HDR 合成を切ると従来の A 単独描画に戻る。プレビューの背景と操作ハンドルは書き出さない。編集履歴はこのページを開いている間の最大 50 件。永続化には JSON 保存を使う。

| シーン | 見どころ |
|---|---|
| 焚き火 | 炎と煙の前後に火の粉を合成 |
| 蒼い炎 | 炎の色相と煙の陰影を変更 |
| 一瞬の閃光 | 0.2〜0.6 秒だけ供給し、停止後も煙を運ぶ |
| 煙の柱 | 発光と粒子の光量をゼロにして密度を観察 |
| 光の川 | 2 種類の粒子を別々の流速で移流 |
| 電光と飛沫 | A が 0.15 秒から 0.28 秒かけて移動。B の火花を到着時の 0.43 秒から再生 |

粒子タブの「表示区間とフェード」は HDR 用。各層の時刻は開始時にゼロに戻る。光量に開始・終了側の smoothstep の積を掛ける。フェードが重なれば最大輝度に届かないことがある。タイムラインの水色が A、橙が煙の供給、紫が B。供給が止まっても熱と煙は消えるまで移流する。煙と粒子の表示区間は独立。

## ゲーム用素材を書き出す

「連番出力」で区間と 12 / 24 / 30 / 60 fps を指定。区間の終端は含まない。例として 0〜2 秒、30 fps なら 60 コマ。処理中の中止で設定と時刻を保持する。ZIP はメモリ上に生成するため、長尺・高解像度では下記の C++ 連続出力も利用できる。

- 透過 PNG 連番は frame_0000.png から始まる。scene.json に設定と出力範囲を記録。
- スプライトシートは 320×180、640×360、1200×675 / コマ。各ページは最大 4096×4096。atlas.json の frames は左上原点の画素単位で page, x, y, width, height, seconds を含む。各矩形の外に端の画素を 2 px 複製。バイリニア用の余白で、多段ミップマップの混色までは防げない。
- RGBA はストレートアルファ。実際のゲーム側での色空間・ブレンド方式に合わせて確認する。

## テスト

ブラウザの検証は Python 3、Playwright、Chromium、g++ のある Linux で実行。時刻の比較にはコンパイラの積和融合を無効にする。

```sh
python3 verify.py
python3 editor_test.py
g++ -std=c++17 -O3 -ffp-contract=off transport_test.cpp -o /tmp/transport
/tmp/transport stress
```

transport_test は単体 4 条件、stress で追加 12 条件を検査する。各条件で 181 時刻の熱・煙を逆順と並べ替え順で比較。約 47 MB の参照フレームは試験専用。editor_test は設定読込、戻す・やり直す、2 ページのシート、ZIP、キャンセル、C++ の連続出力を検査する。

## 煙と炎

HDR 合成で「炎と煙」「煙のみ」「横風」「なし」を切り替える。A の始点と終点を結ぶ直線から熱と煙が発生する。画面を停止すると位置の丸印が見える。A の光量を 0 にしても発生源は残る。煙だけを取り出すには「煙のみ」を選び、A の光量を 0 にして「2 層」を外す。粒子だけの場合は「なし」を選ぶ。

- JSON の gas は発光、煙の濃さ、横風、上昇、乱れ、冷却、輪郭補正、点火、停止、発生半径、ゆらぎ、炎の色相、煙の陰影、中間フレーム補間、圧力反復数の順。6 項目・13 項目・14 項目の旧設定と gas なしの JSON も読み込める。旧形式の例は [fire.json](fire.json)。
- 240×135 の格子で熱と煙を 30 Hz で逆追跡し、双線形補間する。初期状態から 24 ステップ進めた時点が 0 秒。前進時は続きから計算し、ブラウザでは 10 ステップおきに 19 状態を保持し、巻き戻し時には直前の状態を復元。風や発生源を変えると初期化する。6 秒の境界で煙はリセットされる。
- 絵作り用の 2D モデル。圧力投影、燃料の化学反応、3D の奥行きは解かない。A の光とそのグロー用入力を煙で減衰し、炎と煙の色を足し、最後に B の粒子を重ねる。煙があるときはプレビュー背景もアルファ合成する。透過 PNG のアルファは表示用の近似。
- [発光と吸収の測定条件](https://github.com/lagmajin/rendering-notes/blob/main/transport/emitting-slab.md)。比較は次のコマンドで再現できる。

```sh
g++ -std=c++17 -O2 -ffp-contract=off plume_test.cpp -o /tmp/plume_test
/tmp/plume_test
```

## HDR 合成と 2 層の編集

最初は炎と煙の前後に火の粉を表示する。レイヤー A / B を切り替えてから作例を選ぶと、その層だけを置き換える。「2 層」を外すと A のみ表示する。B の設定は保持される。光量 0 で各層を消せる。露出は合成全体に作用する。従来の衝撃波、光輪、レンズフレアは「HDR 合成」を外して使用する。

- 「寿命による色相差」は粒子の誕生から消滅までの変化量（±180°）。年齢比 t を t²(3−2t) で補間する。発生直後に白を混ぜる。光跡本体の年齢は 0。
- 各層の光を float RGB に加算し、縦横 1/4 解像度の発光をぼかして戻す。露出を掛けた後で [Reinhard 基本形](https://github.com/lagmajin/rendering-notes/blob/main/color/reinhard.md) を各チャンネルに一度だけ適用する。発光のための演出用 RGB で測光値ではない。
- 内部 HDR 計算と最終出力は別。出力は 1200×675 の 8 bit RGBA。表示用に 0.65√T + 0.35T を用い、最大チャンネルと煙の不透明度の大きい方をアルファにして RGB を割る。透過素材は黒背景での発光を再現するための近似。Web の背景と操作マーカーは含まない。
- JSON は layers 配列と全体設定を保存する。旧 JSON は従来モードで開く。C++ 出力には arc.hpp、hdr.hpp、plume.hpp、projection.hpp、scene.hpp が必要。Stroke は age を末尾に加えた float 8 個。従来のバイナリを使う場合は再コンパイルする。

HDR をオンにして出力した arc_preset.hpp を置き、次のコマンドで背景なしの RGBA を取得する。Surface は約 17 MB、Plume は約 1.5 MB あるのでヒープまたは静的領域に置き、各フレームで clear → add (A) → Plume::composite → add (B) → resolve の順に使う。

```sh
g++ -std=c++17 -O2 -ffp-contract=off -DARC_PRESET native.cpp -o preset
./preset 0.84 --rgba > frame.rgba
# 開始秒、--rgba、フレーム数、fps。最大 360 枚、最終フレームは 6 秒以内。
./preset 0 --rgba 60 30 | ffmpeg -v error -f rawvideo -pix_fmt rgba -s 1200x675 -r 30 -i - frame_%04d.png
g++ -std=c++17 -O2 hdr_test.cpp -o hdr_test && ./hdr_test
```
## 軌跡と粒子を組み合わせる

粒子 A / B タブで作例を選び、停止中に丸印をドラッグ。移動時間と光跡の太さを 0 にすれば終点からの一斉放射になる。始点から終点への方向が粒子の基準方向。始点と終点を重ねると右向き。重力は下向きが正。カスタム設定は JSON で保存し、C++ 出力で同じパラメーターを使える。

| 作例 | 試す時刻 | 調整例 |
|---|---|---|
| 月弧 | 0.36 秒 | 曲がりの符号を変えて弧を反転 |
| 火花 | 0.24 秒 | 始点を動かして向きを変え、拡散を下げて細い噴流にする |
| 極光 | 0.67 秒 | うねりを下げると複数の筋が同じ曲線に集まる |
| 旧ビーム | 0.41 秒 | 旧形式 JSON の互換モード |
| 星渦 | 0.56 秒 | 渦の速度を +960 → 0 → −960 と動かし、同じ粒子の回転を比較 |
| 光の川 | 0.84 秒 | 流れの強さを 0 と 325 で比較する |
| 火の粉 | 1.20 秒 | 重力を −430 から 0 に変えて浮上と流れの影響を分ける |

新しい作例は同じ arc::motion を使い、2 秒ごとに発生する。sweep は移動秒数 0〜1、bend は中点変位 ±420、weave は筋の振幅 0〜260、ribbon は太さ倍率 0〜2。粒子の spread は横方向の速度係数 0〜5、gravity は ±1600 px/s²、speed は初速の基準 0〜1800 px/s。流れの強さがゼロのとき、各粒子の位置は発生地点に速度 × 年齢 / (1 + 抵抗係数 × 年齢) と重力項を加えた演出用の近似。単発モードでは発生前後に余白があり、継続的な流体の計算は行わない。

互換性のため Params の既定値 sweep=-1 は旧ビーム。以下の球殻に関する説明はそのモードに適用する。verify.py は全作例の JSON 復元と C++ 描画、指定時刻の線分一致を検査する。

## C++17 への組み込み

arc.hpp のみをコピーする。時刻は0〜6秒、座標は左上原点で1200×675。描画先に合わせて座標と線幅を拡大縮小する。

```cpp
arc::Params p;
p.seed = 42;
arc::sample(0.4f, p, [](arc::Stroke s) {
    // (x,y) から (u,v) に width 幅、alpha 不透明度で加算描画
});
```

JSON の各層の points[0] が x,y、points[1] が u,v。power (0.1〜2)、jitter (0〜3)、count (整数0〜650)、burst (0〜2)、seed は Params に、seconds は sample の第1引数に渡す。「読込」で JSON を開くと保存時刻で停止する。

layer 0 は中心線、1 は電光、2 は連続火花、3 は球殻の火花。電光は24 Hzで更新。火花は粒子ごとの発生時刻と初速から重力下の位置を求める。hue、glow、shock、端点の放射状グラデーション、ぼかしの加算は描画側で実装する。template.html の draw を参照。

## 開発

- g++ -std=c++17 test.cpp -o /tmp/arc-test && /tmp/arc-test
- Zig 0.13.0 と Python 3 を用意し sh build.sh で template.html と C++ から index.html を再生成する。

## 調整した値をアプリに反映する

全層の再生と背景合成は [C++17 組み込み手順](INTEGRATION.md) を参照。以下は粒子 A だけを自前で描く場合の例。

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

Chromium、Python Playwright、g++ のある Linux で python3 verify.py を実行すると、ブラウザから出力したプリセットをコンパイルし、各作例の指定時刻で全線分のデータをバイト単位で照合する。光の川の 0.84 秒では HDR 合成後の RGBA も全バイト比較する。

## 従来モードでの着弾の比較

時刻 0.41 秒で停止し、球殻の火花と衝撃波の歪みをそれぞれ 0〜2 で切り替える。旧 JSON の両項目は 0 で読み込む。球殻の量はフラッシュにも連動する。1 秒ごとに新しい球殻が生まれる。

- [球面投影のノート](https://github.com/lagmajin/rendering-notes/blob/main/optics/firework-shell.md) に基づき、単位円内の一様乱数を球面へ変換する。g++ -std=c++17 shell_test.cpp -o /tmp/shell-test && /tmp/shell-test で分布を確認できる。
- [衝撃波のノート](https://github.com/lagmajin/rendering-notes/blob/main/optics/blast-ring.md) の位相勾配を合成後の画面に適用する。C++ 側では描画後に別テクスチャから読み出す。秒の小数部を a、着弾点からの距離を r として u=(r−30−440a)/15。半径方向の読み出し位置を 26 × shock × (1−a)² × u × exp(−u²) px ずらす。中心は変更しない。Web 版は最近傍補間。最大変位が半画素に満たないとき処理を省く。
- 線分以外の光輪、レンズフレア、背景、画面の歪みは template.html の描画例を参照。arc.hpp は計算、render.hpp は独立した CPU 描画を提供する。

## C++17 単体レンダラー

標準ライブラリだけで動作。ブラウザや外部アプリは不要。下の例は Bash 用。引数は 0〜6 秒。

```sh
g++ -std=c++17 -O3 native.cpp -o native
./native 0.41 > frame.ppm
# ブラウザの「C++ 出力」で保存した arc_preset.hpp を同じディレクトリに置いた場合
g++ -std=c++17 -O3 -DARC_PRESET native.cpp -o preset
./preset > preset.ppm
```

`arc::render(width,height,seconds,params,look)` は透明背景の乗算済み RGBA float 配列を行優先で返す。第6引数に同サイズの背景配列を渡すと、その背景にも屈折がかかる。座標は中央フィット。native.cpp の格子と表示用ガンマ補正はデモ専用。Web 版と線分は共通で、CPU 版は有限幅のグロー、チャンネル別 x/(1+x)、乗算済みアルファの双線形補間を使う。装飾リングと浮遊粒子は Web 版のみ。両者の最終画素は異なる。

### ぼかし範囲の比較

[ぼかしの参照範囲](https://github.com/lagmajin/rendering-notes/blob/main/image-processing/blur-bounds.md) を参考に、横と縦の各パスで矩形を更新。境界はゼロ埋め。512×256 の画像に 128×64 の矩形を置き、距離 1, 2, 4, 8, 16 で各方向に重み 1/4, 1/2, 1/4 のフィルターを適用した。

| 矩形左端 | 評価した画素の延べ数 | 全画面との差 |
|---|---:|---:|
| 0 | 114,142 | 0 |
| 192 | 125,116 | 0 |
| 384 | 114,142 | 0 |

全画面は 1,310,720。比較対象はぼかしのみ。処理時間やフレーム全体の短縮率ではない。火花が散らばると矩形が広くなり、削減幅は小さくなる。

```sh
g++ -std=c++17 -O2 render_test.cpp -o render_test && ./render_test
```

render_test.cpp は上記の比較、端点が重なる場合の透明度、衝撃波の内外の変位方向、不正な背景サイズも検査する。

## 星渦の再現と検証

星渦を選び、停止して 0.56 秒に移動。終点が渦の中心になる。渦の速度 swirl は −1200〜1200 px/s（画面座標で正が時計回り）、コア半径 core は 60〜300 px、尾の長さ trail は 0.25〜3 倍。旧 JSON はそれぞれ 0、120、1。旧ビーム以外で使用できる。尾も各時刻の位置を回転してから描く。最大線分数は光跡 16×80 と粒子 650×8 で 6480。

[渦の中心での速度と回転方向](https://github.com/lagmajin/rendering-notes/blob/main/physics/fire-whirl.md) を参考に、粒子の元の軌道に半径依存の回転を適用した。現在半径で角速度を評価するため、半径の変わる粒子を速度場で積分した結果とは異なる。力学的な予測には使わない。

```sh
g++ -std=c++17 -O2 -ffp-contract=off vortex_test.cpp -o /tmp/vortex_test
/tmp/vortex_test
```

固定半径での回転について、半径の変化、倍精度の三角関数との位置差、逆回転後の復元誤差を別々に測る。補正前の比較は作業用コピーで arc.hpp の q を z にし、vortex_test.cpp の position の判定値を 0.5 にして再実行する。

## 連続放出と Curl Noise

「連続放出」を 1 にすると曲線上で発生する粒子が 2 秒周期で循環する。初期位相をずらし、再発生前後にフェードする。単発用の光跡と衝撃波は停止する。透過 PNG は現在時刻の 1200×675 画像で、背景・操作ハンドルを含まない。合成先の歪みは画像には含められない。

- stream は 0 または 1。curl は流速係数 0〜600、cell は格子間隔 80〜320 px。旧設定では順に 0、0、160。
- curl が正のとき、元の軌道の時間微分と静的な 2 層の速度場を足して中点法で積分する。粒子の誕生から 1/120 秒刻みで進め、各尾のサンプルは直前の状態から端数だけ進める。描画履歴を使わず任意時刻を再現する。星渦の回転はその後に適用する。
- [検証ノート](https://github.com/lagmajin/rendering-notes/blob/main/physics/curl-noise.md) の数値は速度場のみでの比較。極端な設定や異なるシードでは誤差が変わる。

```sh
g++ -std=c++17 -O2 -ffp-contract=off flow_test.cpp -o /tmp/flow_test
/tmp/flow_test
```

## 移流の検証と巻き戻し

「輪郭補正」は予測した場を逆方向に運び、往復で失った量の一部を予測に戻す。逆追跡位置の 4 近傍の範囲に制限する。補正が強いと熱の合計も増えるので物理的な保存を仮定しない。陰影とゆらぎは表示時だけに適用し、移流には戻さない。

同じ fire.json で、6 秒に移動してから 0.1 秒ずつ 4.9 秒まで戻す。Chromium で draw() が戻るまでの時間を測る。描画完了待ちを含むフレームレート測定ではない。

```sh
git show 57f404a:index.html > /tmp/arc-before.html
python3 benchmark_seek.py /tmp/arc-before.html index.html
```

## 中間フレーム補間

熱と煙は 30 Hz で更新する。新規シーンは表示時刻がステップ間にある場合に隣接 2 状態を使う。熱は線形補間。煙は線形補間と、流れに沿って両端から運んだ密度を半分ずつ使う。従来の再生を比較するには「炎と煙」の「中間フレーム補間」を 0 にする。粒子時刻は別に評価する。

```sh
g++ -std=c++17 -O3 -ffp-contract=off interpolation_test.cpp -o /tmp/interpolation
/tmp/interpolation
```

各条件で熱・煙・発光指標の RMSE を表示する。行順は前フレーム、線形、流れによる補間、両者の平均、熱と煙の分離。これは 30 Hz の奇数ステップを伏せた実験で、60 Hz での正しさを保証するものではない。

## 煙の流れを整える

「煙の柱」を開き、炎と煙 → 圧力補正の反復を 0 と 16 で切り替える。同じ時刻で煙の幅や巻き込みを比較できる。0 は従来の動き。4〜32 回では逆追跡に使う変位の発散を減らす。横風や上昇を毎ステップ組み立てる 2D の近似で、体積保存の保証はない。表示だけを変える「煙の陰影」と違い、変更時にはシミュレーションを計算し直す。

[反復法の比較と計算コスト](https://github.com/lagmajin/rendering-notes/blob/main/physics/pressure.md) を参照。追加の作業領域は Plume ごとに 388,800 バイト。大きな構造体はヒープか静的領域に置く。

```sh
g++ -std=c++17 -O3 -ffp-contract=off projection_test.cpp -o /tmp/projection
/tmp/projection
# 全6シーン、各6秒を30fpsでC++とブラウザから出力して照合する
python sequence_test.py
```

## 爆発雲の煤と黒体放射

D言語で煤の生成・移流・酸化を計算し、温度に応じて炎の色を変えます。[本編](soot/soot.mp4) · [前作との比較](soot/compare.mp4) · [計算と再生方法](soot/README.md)

[火球表面の細かな房と煙の隙間の光](lobes/README.md) · [比較動画](lobes/compare.mp4)

[流体速度に沿って動く火球の房](advected/README.md) · [本編](advected/advected.mp4) · [前作との比較](advected/compare.mp4)

[火球の巻き込み](rollup/README.md) · [比較動画](rollup/compare.mp4)

[氷結と破砕](rime/README.md) · [動画](rime/rime.mp4)

[氷の熱伝導・相変化・結晶成長](frostfront/README.md) · [本編](frostfront/frostfront.mp4) · [温度と固相率](frostfront/thermal.mp4)

[氷の気泡・亀裂と内部反射](iceoptics/README.md) · [本編](iceoptics/iceoptics.mp4) · [全反射の表示](iceoptics/tir.mp4)

[凍結膨張と亀裂の進展](icefracture/README.md) · [本編](icefracture/icefracture.mp4) · [応力表示](icefracture/stress.mp4)

[厚みを貫く亀裂と氷片の飛散](icespall/README.md) · [本編](icespall/icespall.mp4) · [貫通の可視化](icespall/penetration.mp4)

[氷片同士の衝突・二次破砕・氷粉](iceimpact/README.md) · [本編](iceimpact/iceimpact.mp4) · [スロー比較](iceimpact/compare.mp4)

[氷魔法と白い霧](frostveil/README.md) · [本編](frostveil/frostveil.mp4) · [スロー比較](frostveil/compare.mp4)
