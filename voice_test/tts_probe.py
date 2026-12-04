import asyncio, edge_tts, sys

TEXT = "你好，我是柯塔娜。系統檢查已經完成，一切正常。"
VOICE = "zh-TW-HsiaoChenNeural"

async def main():
    c = edge_tts.Communicate(TEXT, VOICE, rate="+0%", volume="+0%")
    with open("tts_probe.mp3", "wb") as f:
        async for chunk in c.stream():
            if chunk["type"] == "audio":
                f.write(chunk["data"])
    print("生成完成 tts_probe.mp3")

asyncio.run(main())
