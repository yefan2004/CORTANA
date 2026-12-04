"""CORTANA 语音链路最小验证：按 Enter → 录音 → 识别 → 回覆 → 台湾中文语音播放。

用法：
  .venv/bin/python voice_loop.py                # 录 5 秒
  .venv/bin/python voice_loop.py --seconds 6
  .venv/bin/python voice_loop.py --audio xxx.wav  # 跳过录音，直接识别已有文件

说明：
  - 不使用唤醒词，按 Enter 触发；
  - 不修改系统音频配置，播放时通过 PULSE_SINK 环境变量指定模拟输出；
  - AI 回覆后端：默认 echo（占位，明确标注非 AI）；若环境中设置了
    OPENAI_API_KEY（以及可选的 OPENAI_BASE_URL / OPENAI_MODEL），
    则调用 OpenAI 兼容接口生成回覆，密钥不会被打印或写入任何文件。
"""
import argparse
import asyncio
import json
import os
import subprocess
import sys
import time
import urllib.request
import wave

from audio_io import ANALOG_SINK, mp3_to_wav, play

os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")

OUT_DIR = os.path.dirname(os.path.abspath(__file__))
TTS_VOICE = "zh-TW-HsiaoChenNeural"
TTS_RATE = "+0%"
ASR_MODEL = os.environ.get("CORTANA_ASR_MODEL", "small")
TRIM_HEAD = 0.30  # 丢掉 arecord 起录的爆音


def record(path: str, seconds: float) -> str:
    print(f"[1/4] 录音 {seconds:.0f} 秒 —— 请对着麦克风说话…")
    cmd = ["arecord", "-D", "default", "-f", "S16_LE", "-r", "16000",
           "-c", "1", "-d", str(int(round(seconds))), path]
    subprocess.run(cmd, check=True, stderr=subprocess.PIPE)
    _trim_head(path, TRIM_HEAD)
    with wave.open(path, "rb") as w:
        print(f"      录到 {w.getnframes()/w.getframerate():.2f}s，已裁掉起录爆音 {TRIM_HEAD}s")
    return path


def _trim_head(path: str, seconds: float) -> None:
    with wave.open(path, "rb") as w:
        params = w.getparams()
        frames = w.readframes(w.getnframes())
    width = params.sampwidth * params.nchannels
    cut = int(seconds * params.framerate) * width
    with wave.open(path, "wb") as w:
        w.setparams(params)
        w.writeframes(frames[cut:])


def _to_traditional(text: str) -> str:
    """Whisper 输出简体，转成台湾繁体用词（若 opencc 可用）"""
    try:
        from opencc import OpenCC
        return OpenCC("s2twp").convert(text)
    except Exception:
        return text


_MODEL_CACHE = {}


def _get_model():
    """常驻服务里复用同一个 Whisper 实例（首次加载约 1.5 s）"""
    key = ASR_MODEL
    if key not in _MODEL_CACHE:
        from faster_whisper import WhisperModel
        _MODEL_CACHE[key] = WhisperModel(key, device="cpu", compute_type="int8")
    return _MODEL_CACHE[key]


def transcribe(path: str):
    t0 = time.time()
    model = _get_model()
    print(f"[2/4] Whisper({ASR_MODEL}) 就绪，用时 {time.time()-t0:.1f}s，开始识别…")
    segments, info = model.transcribe(
        path, language="zh", beam_size=5, vad_filter=True,
        initial_prompt="以下是台灣中文的對話，請使用繁體中文。")
    raw = "".join(s.text for s in segments).strip()
    text = _to_traditional(raw)
    print(f"      识别(简体原样)：{raw}")
    print(f"      识别(台湾繁体)：{text}  （语言={info.language} p={info.language_probability:.2f}）")
    return text


def reply_ai(question: str) -> str:
    key = os.environ.get("OPENAI_API_KEY")
    if not key:
        return ""
    base = os.environ.get("OPENAI_BASE_URL", "https://api.openai.com/v1").rstrip("/")
    model = os.environ.get("OPENAI_MODEL", "gpt-4o-mini")
    body = json.dumps({
        "model": model,
        "messages": [
            {"role": "system", "content": "你是 CORTANA，用台灣中文（繁體）簡短自然地回覆，一到兩句話。"},
            {"role": "user", "content": question},
        ],
        "temperature": 0.7,
    }).encode("utf-8")
    req = urllib.request.Request(
        base + "/chat/completions", data=body,
        headers={"Content-Type": "application/json", "Authorization": "Bearer " + key})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except Exception:
        # 运行时临时去掉错误代理再试一次（不改系统代理设置）
        saved = {k: os.environ.pop(k) for k in list(os.environ)
                 if k.lower() in ("http_proxy", "https_proxy", "all_proxy")}
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = json.loads(resp.read().decode("utf-8"))
        finally:
            os.environ.update(saved)
    return data["choices"][0]["message"]["content"].strip()


def build_reply(question: str) -> str:
    print("[3/4] 生成回覆…")
    text = reply_ai(question)
    if text:
        print(f"      AI 回覆：{text}")
        return text
    text = f"我听到你说：{question}。目前还没有接入 AI 大脑，这是占位回覆。"
    print("      ⚠ 未配置 OPENAI_API_KEY，使用占位回覆（非 AI 生成）")
    return text


async def _synth(text: str, mp3_path: str) -> None:
    import edge_tts
    c = edge_tts.Communicate(text, TTS_VOICE, rate=TTS_RATE)
    with open(mp3_path, "wb") as f:
        async for chunk in c.stream():
            if chunk["type"] == "audio":
                f.write(chunk["data"])


def speak(text: str, sink: str) -> None:
    mp3 = os.path.join(OUT_DIR, "reply.mp3")
    wav = os.path.join(OUT_DIR, "reply.wav")
    asyncio.run(_synth(text, mp3))
    mp3_to_wav(mp3, wav)
    r = play(wav, sink)
    print(f"[4/4] 播放完成（语音={TTS_VOICE}，返回码={r.returncode}）")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=float, default=5.0)
    ap.add_argument("--audio", default="")
    ap.add_argument("--sink", default=ANALOG_SINK,
                    help="PulseAudio 输出设备（默认模拟输出；HDMI 可能无声）")
    args = ap.parse_args()

    wav = args.audio or os.path.join(OUT_DIR, "input.wav")
    if not args.audio:
        input("按 Enter 开始录音（5 秒）…")
        record(wav, args.seconds)
    else:
        print(f"[1/4] 使用已有音频：{wav}")

    text = transcribe(wav)
    if not text:
        print("未识别到语音，结束。")
        return
    answer = build_reply(text)
    speak(answer, args.sink)


if __name__ == "__main__":
    main()
