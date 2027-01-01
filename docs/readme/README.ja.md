# MP4Flow

[English](../../README.md) · [简体中文](README.zh-CN.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

<p align="center"><img src="../promotion/mp4flow-overview-ja.webp" width="790" alt="MP4Flow — MP4 に変換。 動画編集も手軽に。 動画の一括変換、トリミング、クロップ、結合。"></p>

**軽くて使いやすい macOS 用の動画編集・変換アプリ。** 無料、オープンソース、ローカル処理。 必要に応じて互換再生エンジンをインストールできます。動画変換には別途 FFmpeg と ffprobe が必要な場合があります。

[**Mac 版をダウンロード**](https://github.com/ixiehao/MP4Flow/releases/latest) · [公式サイト](https://ixiehao.github.io/MP4Flow/ja/) · [不具合を報告](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**動作環境：** macOS 13+ · Appleシリコンまたは Intel · FFmpeg と ffprobe（導入方法は下記）。

<img src="../../website/assets/screens/mp4flow-v150-queue-ja-1120.webp" alt="MP4Flow 日本語版。Tears of Steel のクリップを変換キューに追加した画面" width="790" />

## 主な機能

| 機能 | できること |
| --- | --- |
| **スマート変換** | 1本でもまとめてもMP4に。可能なら再エンコードせず、利用できる場合はハードウェアで高速化。 |
| **動画を結合** | 未編集の動画をキューの順に1本に。形式が合えばそのまま結合し、異なる場合は再エンコードで統一。 |
| **書き出し設定** | 目標サイズと音声トラックを指定。文字字幕の保持・焼き込みにも対応。 |
| **キューの復元** | キューと設定を保存。次回起動時に未完了の処理をやり直せます。 |
| **トリミング** | **トリミング → 複数区間** を開きます。 動画を複数の位置で分割し、区間ごとにプレビュー・削除・復元できます。残した区間は 1 つの MP4 に書き出せます。 プレビュー上でマウスホイールやトラックパッドを使って再生位置を移動し、Option キーを押しながら微調整できます。 |
| **クロップ** | 枠をドラッグするかサイズを入力して、余分な画面の端を取り除きます。 |
| **回転** | 縦横比を保ったまま、90° または 180° 回転します。 |
| **縦横比を補正** | 引き伸ばされた映像を補正。リアルタイムプレビュー、プリセット、カスタム比率に対応。 |
| **映像を明るく** | 明るさと暗部を穏やかに調整。プレビューを見ながら仕上がりを確認。 |
| **軽いノイズ低減** | 暗い場面のざらつきを軽減。必要なときだけ、軽いノイズ低減をオンに。 |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer)は、フレーム単位の正確な位置指定に対応する macOS ネイティブ動画プレーヤーです。NextFramePlayerKit 0.3.1 が MP4Flow のトリミングプレビューを支えます。

キューの **映像を編集** でクロップや縦横比を補正。明るさとノイズ低減は **明るさ調整** にあります。**適用** を押してから **変換を開始** で書き出します。

明るさ調整は再エンコードが必要で、HDRは非対応です。ノイズ低減は初期設定でオフ。細部がやや柔らかくなる場合があります。

出力解像度の変更にも対応。動画はMac内で処理します。

## ダウンロードと導入

1. **アプリを入れる。** [最新リリース](https://github.com/ixiehao/MP4Flow/releases/latest). Mac のチップに合う DMG を開き、アプリを「アプリケーション」にドラッグしてください。両版とも Developer ID 署名・Apple 公証済みです。Intel 版は Rosetta で検証済みですが、Intel 実機と旧対応 macOS は未検証です。

オプションの互換バックエンドには LGPL 2.1 以降の FFmpeg と libmpv を使用しています。ライセンスとローカル置換手順は各アプリに同梱され、対応するソース、パッチ、ビルドツールは同じリリースから別途入手できます。 [対応するソースとビルドツール](https://github.com/ixiehao/MP4Flow/releases/latest).

必要なときにヘルプメニューまたはトリミング画面から互換エンジンをインストールできます。

2. **FFmpeg と ffprobe を設定します。** MP4Flow を開き、メニューバーの「ヘルプ → 依存ツールを確認…」を選びます。

   - **Homebrew をインストール済みの場合** ツールが不足している場合は「依存関係をインストール」をクリックします。
   - **Homebrew がない場合** 公式の手順に従い、「Next steps」が表示されたら最後まで実行します。その後 MP4Flow に戻り、「依存関係をインストール」をクリックします。 [Homebrewを開く](https://brew.sh/)

   MP4Flow が FFmpeg と ffprobe を自動で再確認します。両方の準備ができたら変換を開始できます。 [Homebrew の動作要件](https://docs.brew.sh/Installation#macos-requirements)

3. **動画を変換する。** MP4Flow に動画を追加し、**スマート変換（おすすめ）** のまま画質を選び、**変換を開始** をクリックします。

初期設定では元動画と同じフォルダに保存し、既存ファイルは上書きしません。**フォルダを開く** から結果を確認できます。表示言語は Mac のメニューバーの **言語** で切り替えるか、**システムに従う** に設定できます。

## 機能プレビュー

| **トリミング** | **クロップ** |
| :---: | :---: |
| <img src="../../website/assets/screens/mp4flow-v162-trim-ja-840.webp" alt="トリミング — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-crop-ja-840.webp" alt="クロップ — MP4Flow · Tears of Steel" width="405" /> |
| **縦横比を補正** | **明るさとノイズ低減** |
| <img src="../../website/assets/screens/mp4flow-v150-aspect-ja-840.webp" alt="縦横比を補正 — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-adjust-ja-840.webp" alt="明るさとノイズ低減 — MP4Flow · Tears of Steel" width="405" /> |

**書き出し設定**

<img src="../../website/assets/screens/mp4flow-v161-export-ja-960.webp" alt="書き出し設定 — MP4Flow" width="620" />

デモ映像：[Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)。映画の一部を編集して使用。画面写真は端の切り取り・縮小あり。[素材のクレジット](../MEDIA-CREDITS.md)。

## 困ったときは

- **FFmpeg や ffprobe が見つからない：** 導入後、**環境チェック → 再確認** を選びます。MP4Flow に両ツールは同梱されていません。
- Developer ID 署名・Apple 公証済み.
- **変換に失敗する：** **失敗項目を再追加** で再試行します。編集や高画質拡大の失敗なら、先にスマート変換で新しい MP4 を作り、そのファイルを追加して試してください。解決しない場合は macOS・アプリのバージョンとエラー文を添えて[報告](https://github.com/ixiehao/MP4Flow/issues/new/choose)してください。非公開動画の添付は不要です。

## 変換前に

カバー画像を除き、最初の映像とすべての音声トラックを既定で保持します。**書き出し設定** で音声、文字字幕、目標サイズを選べます。サイズは概算で、圧縮により画質が低下する場合があります。コンテナメタデータとチャプターは既定で削除します。タイトル、作成者、チャプターを残したい場合は同じ画面で保持できます。

文字字幕の焼き込みには libass 対応の FFmpeg（例：`brew install ffmpeg-full`）が必要です。字幕は既定では保持しません。キューと設定はこの Mac に保存され、未完了の処理は **変換を開始** を押すと最初から再実行します。

<details>
<summary>オプション：スマート高画質拡大</summary>

実験的な機能です。Appleシリコン、macOS 27+、Apple VideoToolbox が対応する拡大率が必要です。クロップ・回転・縦横比補正・明るさ調整とは併用できません。初回に macOS がシステムモデルをダウンロードする場合があります。通常の解像度変更では、失われた細部は復元できません。

</details>

## オープンソースとライセンス

開発者：[ixiehao](https://github.com/ixiehao) · [MIT License](../../LICENSE)。macOS 標準フォントと [Tabler Icons Outline](https://github.com/tabler/tabler-icons)（[MIT 表記](../../AppResources/ASSET_NOTICES.md)）を使用。FFmpeg は別途導入し、ライセンスはそのビルドに従います。

[ソースからビルド](../DEVELOPMENT.md) · [開発に参加](../CONTRIBUTING.md) · [プライバシー](../legal/PRIVACY.ja.md) · [第三者の権利表記](../legal/NOTICE.ja.md)
