"""音频小工具：MP3→WAV 转换与播放（依赖 PyAV，随 faster-whisper 一同安装）"""
import os
import subprocess
import wave

import av

ANALOG_SINK = "alsa_output.pci-0000_00_1f.3.analog-stereo"


def mp3_to_wav(src, dst, rate=24000):
    """用 PyAV 解码为 16-bit 单声道 WAV，便于 paplay 播放（本机无 ffmpeg 命令）"""
    container = av.open(src)
    stream = container.streams.audio[0]
    resampler = av.AudioResampler(format="s16", layout="mono", rate=rate)
    frames = []
    for frame in container.decode(stream):
        for out in resampler.resample(frame):
            frames.append(out)
    for out in resampler.resample(None):
        frames.append(out)
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        for f in frames:
            w.writeframes(bytes(f.planes[0]))
    container.close()
    return dst


def play(wav_path, sink=None):
    env = dict(os.environ)
    if sink:
        env["PULSE_SINK"] = sink
    return subprocess.run(["paplay", wav_path], env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=120)


if __name__ == "__main__":
    import sys
    src = sys.argv[1]
    dst = os.path.splitext(src)[0] + ".wav"
    mp3_to_wav(src, dst)
    print("WAV:", dst, os.path.getsize(dst), "bytes")
    r = play(dst, ANALOG_SINK)
    print("播放返回码:", r.returncode, r.stderr.decode()[:200])
