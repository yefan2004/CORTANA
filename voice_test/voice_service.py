"""CORTANA 语音常驻服务（WebSocket 127.0.0.1:8765）

Godot → Python : {"cmd":"listen"}
Python → Godot : state(listening/thinking/speaking/idle) / transcript / response / error

环境变量（不写入任何文件）：
  OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL    DeepSeek 配置
  CORTANA_REPLY_MODE=echo     仅测试：不调 API，用固定回覆跑通 UI/TTS
  CORTANA_TEST_AUDIO=<路径>   仅测试：用已有音频代替麦克风录音
"""
import asyncio
import json
import os
import sys
import time

os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")
os.environ.setdefault("HF_HUB_DISABLE_XET", "1")

import websockets

from audio_io import ANALOG_SINK, mp3_to_wav, play
import voice_loop as vl

HOST = "127.0.0.1"
PORT = 8765
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
SECONDS = float(os.environ.get("CORTANA_RECORD_SECONDS", "5"))
SINK = os.environ.get("CORTANA_SINK", ANALOG_SINK)
MODE = os.environ.get("CORTANA_REPLY_MODE", "deepseek")
BUSY = False


def log(msg):
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


async def send(ws, obj):
    await ws.send(json.dumps(obj, ensure_ascii=False))
    log(f"→ {obj}")


async def do_listen(ws):
    global BUSY
    if BUSY:
        log("收到 listen，但上一轮仍在处理，忽略")
        return
    BUSY = True
    try:
        await send(ws, {"event": "state", "value": "listening"})

        wav = os.path.join(OUT_DIR, "input.wav")
        injected = os.environ.get("CORTANA_TEST_AUDIO", "")
        if injected:
            wav = injected
            log(f"测试模式：使用已有音频 {wav}")
        else:
            await asyncio.to_thread(vl.record, wav, SECONDS)

        text = await asyncio.to_thread(vl.transcribe, wav)
        await send(ws, {"event": "transcript", "text": text})
        if not text:
            await send(ws, {"event": "error", "message": "未识别到语音"})
            await send(ws, {"event": "state", "value": "idle"})
            return

        await send(ws, {"event": "state", "value": "thinking"})

        if MODE == "echo":
            reply = f"（測試回覆）我聽到你說：{text}"
        else:
            if not os.environ.get("OPENAI_API_KEY"):
                await send(ws, {"event": "error", "message": "未配置 OPENAI_API_KEY"})
                await send(ws, {"event": "state", "value": "idle"})
                return
            reply = await asyncio.to_thread(vl.reply_ai, text)
            if not reply:
                raise RuntimeError("AI 返回为空")
        await send(ws, {"event": "response", "text": reply})

        mp3 = os.path.join(OUT_DIR, "reply.mp3")
        out_wav = os.path.join(OUT_DIR, "reply.wav")
        await vl._synth(reply, mp3)
        mp3_to_wav(mp3, out_wav)

        # 关键：先发 speaking，再真正播放；播放（阻塞）结束后才发 idle
        await send(ws, {"event": "state", "value": "speaking"})
        r = await asyncio.to_thread(play, out_wav, SINK)
        log(f"播放返回码={r.returncode}")
        await send(ws, {"event": "state", "value": "idle"})
    except Exception as e:
        log(f"处理失败: {e}")
        await send(ws, {"event": "error", "message": str(e)[:300]})
        await send(ws, {"event": "state", "value": "idle"})
    finally:
        BUSY = False


async def handler(ws):
    peer = ws.remote_address
    log(f"客户端已连接 {peer}")
    await send(ws, {"event": "state", "value": "idle"})
    try:
        async for raw in ws:
            try:
                msg = json.loads(raw)
            except Exception:
                await send(ws, {"event": "error", "message": "非法 JSON"})
                continue
            cmd = msg.get("cmd")
            log(f"← {msg}")
            if cmd == "listen":
                await do_listen(ws)
            elif cmd == "ping":
                await send(ws, {"event": "state", "value": "idle"})
            else:
                await send(ws, {"event": "error", "message": f"未知指令: {cmd}"})
    except websockets.ConnectionClosed:
        log(f"客户端断开 {peer}")


async def main():
    log(f"回复模式={MODE}")
    log(f"OPENAI_API_KEY 是否存在: {'是' if os.environ.get('OPENAI_API_KEY') else '否'}")
    log(f"BASE_URL={os.environ.get('OPENAI_BASE_URL', '(默认)')} MODEL={os.environ.get('OPENAI_MODEL', '(默认)')}")
    log("预热 Whisper 模型…")
    await asyncio.to_thread(vl._get_model)
    log("模型就绪")
    async with websockets.serve(handler, HOST, PORT, ping_interval=20, ping_timeout=20):
        log(f"WebSocket 服务已启动 ws://{HOST}:{PORT}")
        await asyncio.Future()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n服务已停止")
