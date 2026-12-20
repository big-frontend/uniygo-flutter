# CardLive 音频来源

- `roar.wav` 为合成的 2.4 秒龙吼，使用变调锯齿波、次谐波和带通噪声，配合张口动作播放。
- `breach.wav`、`blast.wav`、`thunder.wav` 均为本地合成音效，分别用于破墙、爆裂疾风弹和放电。天空龙双口发射和电光人的闪电枪共用放电音效。
- `summon.wav`：复用仓库 `apps/uniygopro/assets/sounds/duel/special_summon.wav`，随怪兽真正显现触发。
- `venue_ambient.wav`：光宗信吉《熱き決闘者たち》的 **30 秒 Apple Music/iTunes 公开试听片段**，替换原来的 8 秒会场音。将下列 AAC 试听转为 44.1 kHz、16 位立体声 PCM WAV，未拼接、未变速；网络试听不可达时回退播放，并沿用播放器循环。此资源是试听片段，不是完整版或免版权曲目。
- 默认 BGM：光宗信吉《熱き決闘者たち》，Apple Music/iTunes 公开试听流，曲目 ID `6810162436`。从 iTunes Search API 查询得到 `previewUrl`，应用直接流式播放并循环，不打包完整原曲。
- 曲目来源：https://music.apple.com/jp/album/6810162424?i=6810162436
- 本地试听片段来源：https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/94/47/fd/9447fdeb-1f0b-cce2-df50-bb2ccd82c82b/mzaf_16762893395703768339.plus.aac.p.m4a
- 当前预览流经媒体探测为 30 秒；原版完整曲目约 1 分 38 秒。菜单中的完整版入口打开官方平台，不表示应用已取得完整版音频。

音乐菜单可重新播放网络试听或导入本地 MP3/WAV/M4A/OGG；离开页面会释放 BGM 和音效播放器。
