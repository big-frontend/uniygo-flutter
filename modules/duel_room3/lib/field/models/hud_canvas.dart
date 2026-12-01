/// 设计稿主视觉画布尺寸（F00 / F14 都是 1600×900）。
///
/// 页面上所有 HUD 常量都按这张画布给（单位「设计 px」），运行期只乘一个
/// 缩放系数 `s = 屏高 / 900` 换成逻辑像素。宽度方向不做等比缩放：
/// 比 1600 宽的画幅多出来的部分交给「贴边 / 居中」两套锚点各自消化。
library;

const double kHudDesignWidth = 1600;
const double kHudDesignHeight = 900;
