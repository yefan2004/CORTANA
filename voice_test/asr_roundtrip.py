"""往返测试：用 edge-tts 生成台湾中文语音，再用 faster-whisper 识别回来。"""
import asyncio
import os
import sys
import time

os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")

import edge_tts
from faster_whisper import WhisperModel

OUT_DIR = os.path.dirname(os.path.abspath(__file__))
TEXTS = [
    ("zh-TW-HsiaoChenNeural", "你好，我是柯塔娜。今天的系統檢查已經完成，一切正常。"),
    ("zh-TW-HsiaoYuNeural", "請告訴我現在的天氣，順便提醒我下午三點要開會。"),
]


async def synth(voice, text, path):
    c = edge_tts.Communicate(text, voice)
    with open(path, "wb") as f:
        async for chunk in c.stream():
            if chunk["type"] == "audio":
                f.write(chunk["data"])


def main():
    model_size = sys.argv[1] if len(sys.argv) > 1 else "small"
    print(f"[INFO] 加载 faster-whisper 模型: {model_size} (HF_ENDPOINT={os.environ['HF_ENDPOINT']})")
    t0 = time.time()
    model = WhisperModel(model_size, device="cpu", compute_type="int8")
    print(f"[INFO] 模型加载耗时 {time.time()-t0:.1f}s")

    for i, (voice, text) in enumerate(TEXTS):
        mp3 = os.path.join(OUT_DIR, f"roundtrip_{i}.mp3")
        if not os.path.exists(mp3):
            asyncio.run(synth(voice, text, mp3))
        t1 = time.time()
        segments, info = model.transcribe(mp3, language="zh", beam_size=5, vad_filter=True)
        got = "".join(s.text for s in segments).strip()
        dt = time.time() - t1
        print(f"\n[案例 {i}] 声音={voice}")
        print(f"  原文: {text}")
        print(f"  识别: {got}")
        print(f"  语言={info.language}(p={info.language_probability:.2f}) 耗时={dt:.1f}s")


if __name__ == "__main__":
    main()
