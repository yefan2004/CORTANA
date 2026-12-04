# CORTANA

Ubuntu 上的全屏 3D 全息 AI 助手原型（Godot 4.7.2 + Python 语音链路）。

## 截图

**3D 原型**：Halo 4 Cortana 模型（原始材质）· Idle 循环 · 全息光柱与地板网格

![3D 原型](docs/images/prototype.jpg)

**语音交互**：按 `F2` → 录音识别 → 字幕显示 → DeepSeek 回覆 → 台湾中文女声播报

| LISTENING | SPEAKING | IDLE（含双向字幕） |
|---|---|---|
| ![listening](docs/images/ui_listening.jpg) | ![speaking](docs/images/ui_speaking.jpg) | ![idle](docs/images/ui_idle.jpg) |

## 目录

| 路径 | 说明 |
|---|---|
| `prototype/` | Godot 4.7.2 全屏 3D 原型：Halo 4 Cortana 模型、全息环境、字幕/状态 UI、F2 语音触发 |
| `voice_test/` | Python 语音服务：录音 → Whisper 识别 → DeepSeek 回覆 → Edge TTS 台湾中文女声播放 |
| `tests/` | 三个独立验证工程（最小 3D 场景、模型导入、Idle 动画） |

> `engine/`（Godot 4.5/4.7、Blender 4.5.17 本地发行版）、`voice_test/.venv/`、`assets/` 原始素材包**不入库**，见 `.gitignore`。

## 运行

### Godot 原型

```bash
/home/leo/Documents/CORTANA/engine/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 \
  --path /home/leo/Documents/CORTANA/prototype
```

全屏 2560×1440，`ESC` 退出，`F2` 触发一次语音对话。

### Python 语音服务

```bash
cd voice_test
python3 -m venv .venv && .venv/bin/pip install faster-whisper edge-tts opencc-python-reimplemented websockets
export OPENAI_API_KEY=...            # DeepSeek 密钥，按需自行注入
export OPENAI_BASE_URL=https://api.deepseek.com
export OPENAI_MODEL=deepseek-flash
HF_ENDPOINT=https://hf-mirror.com HF_HUB_DISABLE_XET=1 .venv/bin/python voice_service.py
```

服务监听 `ws://127.0.0.1:8765`，与 Godot 通过 JSON 消息通信：

```
Godot → Python : {"cmd":"listen"}
Python → Godot : state(listening/thinking/speaking/idle) / transcript / response / error
```

测试用环境变量：`CORTANA_REPLY_MODE=echo`（跳过 API）、`CORTANA_TEST_AUDIO=<音频>`（代替麦克风）、`CORTANA_RECORD_SECONDS`、`CORTANA_SINK`。

## 运行环境

- Ubuntu 22.04.5 LTS / NVIDIA RTX 4060 Laptop（驱动 595.99.02），Godot Forward+ / Vulkan
- Godot 4.7.2 stable、Blender 4.5.17 LTS（本地目录，未改 PATH）
- Python 3.10.12（venv 由 uv 创建，用户空间）

## 第三方资源与许可

- 人物模型：**Halo 4 Cortana** by *Bornstellar Makes Eternallasting*（Sketchfab，`jameslucino117`），
  许可 **CC BY-NC 4.0**（署名 + 禁止商业使用）。`prototype/assets/models/cortana_idle.glb`
  是在该模型基础上新增 Idle 动画的衍生文件，**仅限非商业使用**；Halo 相关角色版权归 Microsoft / 343 Industries。
- 本项目代码未包含任何 API Key；密钥一律通过环境变量注入。

## 当前状态

- 人物使用 GLB 自带原始材质（未使用自定义全息 Shader）
- Idle 动画循环播放，Twerking 保留但不自动播放
- 语音链路已在 echo 模式完成 3 轮联调；DeepSeek 真实问答需自行提供密钥后验证
