# WordPeek — macOS 跨应用划词查词、发音与生词本

WordPeek 是一款使用原生 **Swift + SwiftUI + AppKit** 编写的轻量级 macOS 菜单栏查词工具，专为英语阅读场景设计：在任意网页或桌面应用中选中英文，按下快捷键即可立刻看到中文释义、听美音/英音朗读，并一键收录到本地生词本随时复习。

## 核心功能（第一、二阶段）

- **跨应用全局取词**：支持 Safari、Chrome、PDF 阅读器、微信、Notion、VS Code、终端等任意 macOS 应用。优先通过 macOS Accessibility API (`AXUIElement`) 静默取词，不支持的应用自动安全回退到剪贴板方案并还原原剪贴板内容。
- **鼠标旁悬浮释义卡片（支持钉选固定）**：不抢占当前窗口焦点，点击外部或按 `Esc` 自动关闭；点击右上角图钉「钉选」到桌面任意位置后，使用快捷键查词会固定在该位置直接更新内容，不会跳动到鼠标位置。
- **双快捷键模式（发音 / 静音）**：
  - **`⌥ Option + D`**（默认）：拾取选中英文并自动朗读发音。
  - **`⌥ Option + S`**（默认）：拾取选中英文且**不发音**（安静查词，适合会议、办公室或图书馆）。
  - 两个快捷键均可在菜单栏或设置中独立自定义。
- **中文释义 + 音标 + 朗读发音**：
  - 本地离线：调用 macOS 系统词典秒级响应。
  - 在线增强：自动获取中文词义、词性分类、IPA 音标、英英释义、例句及句子翻译。
  - 发音支持：支持**美音 / 英音**在线真人朗读并本地缓存，离线或长句自动切换 macOS 原生 `AVSpeechSynthesizer`。
- **本地 SQLite 生词本**：
  - 数据保存在 `~/Library/Application Support/WordPeek/vocabulary.sqlite`。
  - 支持一键收录/取消收录、自动记录来源 App、全文搜索、按掌握程度筛选、添加个人记忆笔记、导出 CSV（可直接导入 Excel / Notion / Anki）。
- **复习卡片模式**：内置交互式 Flashcard 复习模式，隐藏中文、播放发音、翻面核对并标记掌握程度。

## 快捷键一览

| 快捷键 | 生效范围 | 作用 |
| :--- | :--- | :--- |
| **`⌥ Option + D`** | 全局（任意应用） | 拾取选中英文、弹出释义并**自动发音**（可更换为 `⌥Q` / `⌃⇧D`） |
| **`⌥ Option + S`** | 全局（任意应用） | 拾取选中英文、弹出释义但**不发音**（可更换为 `⌥⇧D` / `⌥F` / `⌃⇧S`） |
| **`Esc`** | 悬浮查词窗口内 | 关闭悬浮查词窗口 |
| **`Enter`** | 悬浮查词输入框内 | 手动输入单词/句子后回车查询 |
| **`⌘ + B`** | 菜单栏展开时 | 打开生词本窗口 |
| **`⌘ + F`** | 菜单栏展开时 | 打开空白手动查词弹窗 |
| **`⌘ + Q`** | 菜单栏展开时 | 退出 WordPeek |

## 下载与安装

直接前往本仓库的 **Releases** 页面下载 `WordPeek-x.x.x-macOS-Universal.dmg`（同时支持 Apple Silicon 和 Intel Mac，需 macOS 13.0 及以上）。

1. 双击 `.dmg` 文件，将 `WordPeek.app` 拖入 `Applications` 文件夹。
2. 由于项目暂未使用付费 Apple Developer 证书公证，首次启动前如果 macOS 提示“无法验证开发者”或“文件已损坏”，请在终端运行一次：
   ```bash
   xattr -cr /Applications/WordPeek.app
   ```
3. 启动后，WordPeek 会常驻在顶部菜单栏。前往 **系统设置 → 隐私与安全性 → 辅助功能** 勾选 `WordPeek`，即可在任意应用中划选英文后按 **`Option + D`**（发音）或 **`Option + S`**（静音）弹出查词卡片。

## 本地开发构建（macOS）

```bash
# 运行单元测试
swift test

# 本地打包 Universal .app / .dmg / .zip
chmod +x scripts/package_app.sh scripts/generate_icon.swift
./scripts/package_app.sh 0.1.0
```

## 发版流程

推送一个 `v*` 标签（例如 `git tag v0.1.0 && git push origin v0.1.0`），或在 GitHub Actions 中手动触发 **Release macOS App** 工作流，即可自动编译打包并发布到 GitHub Releases。
