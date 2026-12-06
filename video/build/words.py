import json,subprocess,numpy as np
def load(f):
    b=subprocess.run(["ffmpeg","-v","error","-i",f,"-f","f32le","-ac","1","-ar","16000","-"],capture_output=True).stdout
    return np.frombuffer(b,np.float32)
from faster_whisper import WhisperModel
m=WhisperModel("medium.en",device="cpu",compute_type="int8",cpu_threads=12)
for n in range(1,12):
    segs,_=m.transcribe(load(f"build/audio/{n}.wav"),word_timestamps=True,beam_size=5,vad_filter=False)
    W=[]; text=[]
    for s in segs:
        text.append(s.text.strip())
        for w in s.words: W.append({"w":w.word.strip(),"s":round(w.start,3),"e":round(w.end,3),"p":round(w.probability,3)})
    json.dump({"text":" ".join(text),"words":W},open(f"build/words/{n}.json","w"),indent=0)
    print(n," ".join(text),flush=True)
