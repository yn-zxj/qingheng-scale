<div align="center">
  <img src="docs/app_icon_rounded.png" width="96" height="96" alt="轻衡 App 图标" />
  <h1>轻衡 · QingHeng Scale</h1>
  <p>专为 <strong>小米体脂秤 2（XMTZC05HM / MIBFS）</strong> 打造的极简、纯本地 Flutter 体重与体成分管理 App</p>
  <p>
    <img src="https://img.shields.io/badge/Flutter-3.x-0D9488?style=flat-square" alt="Flutter" />
    <img src="https://img.shields.io/badge/APK-~10%20MB-16A34A?style=flat-square" alt="APK Size" />
    <img src="https://img.shields.io/badge/Scale-XMTZC05HM%20(0x181B)-2563EB?style=flat-square" alt="XMTZC05HM" />
    <img src="https://img.shields.io/badge/Privacy-100%25%20Local-52525B?style=flat-square" alt="Local First" />
  </p>
</div>

---

## 为什么做这个 App？

小米体脂秤 2（型号 `XMTZC05HM`，华米代工）无法原生接入米家，官方需安装体积 200+ MB 且夹杂大量社区/广告模块的 Zepp Life。而这款体脂秤底层采用**明文 BLE 广播协议（`UUID 0x181B`）**——「轻衡」砍掉一切账号、广告与冗余功能，只专注于把**称重、体成分分析、趋势追踪与平衡训练**做到极简、顺手、好看。

## 真机实拍演示

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01_home_light.png" width="180" alt="首页实时称重与体成分" /><br/><sub><b>首页 · 实时称重 & 体成分</b></sub></td>
    <td align="center"><img src="docs/screenshots/02_trends.png" width="180" alt="单指标彩色趋势曲线" /><br/><sub><b>趋势 · 单指标彩色曲线</b></sub></td>
    <td align="center"><img src="docs/screenshots/03_balance.png" width="180" alt="闭眼单脚平衡力测试" /><br/><sub><b>平衡 · 闭眼单脚计时</b></sub></td>
    <td align="center"><img src="docs/screenshots/04_tools.png" width="180" alt="小物件称重与家庭成员" /><br/><sub><b>小物件去皮 & 家庭成员</b></sub></td>
    <td align="center"><img src="docs/screenshots/05_ai_advisor.png" width="180" alt="AI 健康顾问" /><br/><sub><b>AI 健康顾问 · 指标解读</b></sub></td>
  </tr>
</table>

---

## 核心特性

* **动态实时称重舞台（绝不等稳定才显示）**：被动监听 `XMTZC05HM` 广播流，未稳定前每一帧重量变化均通过等宽字体（`monospace` + `tabularFigures`）与实时波形流畅跳动，历经 `实时称重中 → 体重锁定 · 测体脂中 → 自动保存`。
* **参考 `openScale` 的完整离线体成分引擎**：数据库仅持久化无损原始 `weight_kg + impedance`，本地实时算出 **BMI、体脂率、肌肉量、水分率、内脏脂肪、骨量、蛋白质、基础代谢（BMR）、理想体重、身体年龄、体型评估与身体得分**，支持 `kg / 斤` 一键切换。
* **科学推荐目标体重**：基于中国成人健康 BMI 区间（`18.5–23.9`）结合性别与年龄自动计算理想目标体重，支持随时手动自定义或一键恢复推荐。
* **多用户自动识别**：登记家庭成员后，上秤按近期体重区间（`±4.5 kg`）自动归属并切换成员；遇冲突区间或访客时弹出非阻塞确认卡。
* **频繁称重智能合并**：可配置时间窗口（默认 5 分钟内），同一成员连续多次上秤自动合并为一条最新完整记录，同时提供 `Undo Toast` 一键拆分为独立记录。
* **闭眼单脚平衡力测试**：实时监听重量流，单脚上秤自动震动开表并绘制重心晃动波形，另一脚触地（重量骤降）或离秤自动停表，按国民体质常模评级并记录历史。
* **极简小物件称重**：支持 `100g` 起测（`< 10 kg` 自动隔离，绝不污染人体体重库），实时显示 `g / kg / 斤` 与一键去皮归零（Tare）。
* **AI 健康顾问（可选）**：零依赖原生 `dart:io` 直连 **DeepSeek / OpenAI / 任意 OpenAI 兼容接口**，密钥纯本地脱敏保存；自动汇总不达标指标并生成结构化饮食、运动与阶段目标建议。
* **极致体验与 10 MB 轻量包体**：Impeller 原生 GLSL 丝绸流光 Shader（后台 0 FPS 省电护栏）、悬浮胶囊底栏、固定顶栏与纵/横向柔和边缘渐隐、明暗双模式 + 4 套 WCAG 2.2 AA 主题强调色；`arm64-v8a` Release 包仅 **~10 MB**。

---

## 下载安装

前往本仓库右侧 **[Releases](../../releases)** 页面，下载最新版 `qingheng-scale-*-arm64-v8a.apk`（绝大多数现代安卓手机均选 `arm64-v8a`）直接安装即可。

> **首次使用提示**：打开 App 后请授予「附近设备 / 蓝牙扫描」权限（Android 11 及以下需开启位置权限），无需系统蓝牙配对，直接赤脚站上小米体脂秤 2 即可自动同步。

---

## 本地构建与自动发布流水线

### 本地开发与编译
```bash
flutter pub get
flutter analyze
flutter test

# 编译极致瘦身 arm64 Release APK (~10 MB)
flutter build apk --release \
  --target-platform android-arm64 \
  --obfuscate \
  --split-debug-info=build/debug-info
```

### GitHub Actions 自动发布
本项目内置 [`.github/workflows/release.yml`](.github/workflows/release.yml)：
* 每次推送至 `main` 分支自动执行 `flutter analyze`、`flutter test` 与双架构 Release APK 编译校验。
* 推送版本号 Tag（如 `v1.0.0`）或在 Actions 页面手动触发 `workflow_dispatch` 填写版本号，将自动构建 `arm64-v8a` / `armeabi-v7a` APK 与 `checksums.txt` 并发布到 **GitHub Releases**：

```bash
git tag v1.0.0
git push origin v1.0.0
```

---

## 致谢与协议

* 体成分算法与 `XMTZC05HM` (`0x181B`) 蓝牙广播协议参考开源社区项目 [openScale](https://github.com/oliexdev/openScale) 与 `xiaomi_mi_scale`。
* 本项目采用 [MIT License](LICENSE) 开源，健康指标与 AI 建议仅供日常健康管理参考，不替代专业医疗诊断。
