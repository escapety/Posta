# Posta

macOS 剪切板历史管理工具。常驻菜单栏，自动记录复制历史，快捷键快速调出，选中即输入。

## 功能

- **剪切板监控** - 自动记录复制内容（文本、URL、图片、文件路径）
- **快捷键唤出** - 默认 `Shift + Option + V`，可在设置中自定义
- **直接输入** - 选中历史条目后直接在光标位置输入，不覆盖当前剪切板
- **数字键快选** - 按 `1-9` 直接选中对应条目
- **分页浏览** - `Tab` / `Shift+Tab` 翻页，每页 9 条
- **搜索** - 实时搜索历史内容和来源应用
- **收藏** - 标记常用条目，不会被自动清理
- **隐私保护** - 自动排除密码管理器（1Password、Bitwarden 等）内容
- **去重** - 连续复制相同内容不重复记录
- **纯本地** - 数据 100% 存储在本地 SQLite，零网络请求，零外部依赖

## 安装

### 方式一：DMG 安装（推荐）

1. 下载 `Posta-1.0.0.dmg`
2. 双击打开 DMG
3. 将 `Posta.app` 拖入 `Applications` 文件夹
4. 从启动台或 Spotlight 搜索 `Posta` 打开

> 首次打开如果提示"无法验证开发者"，请到 **系统设置 → 隐私与安全性** 中点击"仍要打开"。

### 方式二：从源码构建

需要 macOS 13+ 和 Swift 工具链（Xcode Command Line Tools）。

```bash
git clone <repo-url>
cd posta

# 构建并生成 .app
bash scripts/build-app.sh

# 安装到 Applications
cp -r Posta.app /Applications/
```

## 使用

### 基本操作

| 操作 | 说明 |
|------|------|
| `Shift + Option + V` | 唤出 / 关闭历史面板 |
| `1` - `9` | 快速选中并输入对应条目 |
| `↑` `↓` | 上下移动选中项 |
| `Enter` | 确认选中并输入 |
| `Tab` | 下一页 |
| `Shift + Tab` | 上一页 |
| `Esc` | 关闭面板 |

### 菜单栏

启动后应用常驻菜单栏（屏幕右上角剪切板图标）：

- **左键点击** - 打开历史面板
- **右键点击** - 显示菜单（设置、清空历史、退出）

### 设置

右键菜单栏图标 → Settings，可配置：

- **快捷键修饰键** - Shift+Option / Shift+Cmd / Ctrl+Cmd / Ctrl+Option / Ctrl+Shift
- **最大历史条数** - 50 / 100 / 200 / 500 / 1000
- **轮询间隔** - 0.3s / 0.5s / 1.0s
- **清空历史** - 可选保留收藏

### 权限

应用需要 **辅助功能权限** 来模拟键盘输入。首次启动会自动弹出授权提示：

**系统设置 → 隐私与安全性 → 辅助功能** → 允许 Posta

## 构建脚本

```bash
# 构建 .app
bash scripts/build-app.sh

# 构建 DMG 安装镜像（用于分发）
bash scripts/build-dmg.sh

# 生成应用图标（仅在修改图标时需要）
swift scripts/generate_icon.swift && iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns
```

## 项目结构

```
Sources/
├── App/
│   ├── PostaApp.swift              # 应用入口
│   └── AppDelegate.swift           # 菜单栏、浮动面板、生命周期
├── Models/
│   └── ClipboardItem.swift         # 数据模型
├── Services/
│   ├── ClipboardMonitor.swift      # 剪切板轮询监控
│   ├── StorageService.swift        # SQLite 持久化（原生 C API）
│   ├── HotKeyService.swift         # 全局快捷键（Carbon API）
│   └── PasteService.swift          # 键盘输入模拟（CGEvent）
├── Views/
│   ├── ClipboardHistoryView.swift  # 历史面板主视图（分页）
│   ├── ClipboardItemRow.swift      # 单条记录行
│   └── SettingsView.swift          # 设置页
└── Utils/
    └── Constants.swift             # 常量配置

scripts/
├── build-app.sh                    # 构建 .app
├── build-dmg.sh                    # 构建 DMG
└── generate_icon.swift             # 生成应用图标

Resources/
├── Info.plist                      # 应用元数据
└── AppIcon.icns                    # 应用图标
```

## 技术栈

- **语言**: Swift
- **UI**: SwiftUI + AppKit
- **存储**: SQLite3（macOS 系统自带，原生 C API）
- **快捷键**: Carbon Event API
- **键盘输入**: CGEvent + `keyboardSetUnicodeString`
- **外部依赖**: 无

## 数据存储

所有数据存储在 `~/Library/Application Support/Posta/`：

- `clipboard_history.sqlite` - 历史记录数据库
- `images/` - 复制的图片文件

## 系统要求

- macOS 13.0 (Ventura) 或更高版本

## License

MIT
