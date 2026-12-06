import subprocess,re,json,os,glob
A='build/audio'; os.makedirs(A,exist_ok=True)
def src(n):
    for p in (f'audio/{n}.m4a',f'audio/{n} 2.m4a'):
        if os.path.exists(p): return p
def run(c): return subprocess.run(c,capture_output=True,text=True)
rep={}
for n in range(1,12):
    s=src(n); clean=f'{A}/{n}_clean.wav'
    run(['ffmpeg','-v','error','-y','-i',s,'-af','highpass=f=80,afftdn=nf=-25','-ac','1','-ar','48000',clean])
    dur=float(run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',clean]).stdout)
    out=run(['ffmpeg','-i',clean,'-af','silencedetect=noise=-40dB:d=0.3','-f','null','-']).stderr
    st=[float(x) for x in re.findall(r'silence_start: ([\d.]+)',out)]
    en=[float(x) for x in re.findall(r'silence_end: ([\d.]+)',out)]
    if len(en)<len(st): en.append(dur)
    gaps=list(zip(st,en))
    # speech start/end
    a=0.0; b=dur
    if gaps and gaps[0][0]<=0.01: a=max(0,gaps[0][1]-0.15); gaps=gaps[1:]
    if gaps and gaps[-1][1]>=dur-0.01: b=min(dur,gaps[-1][0]+0.15); gaps=gaps[:-1]
    keep=[]; cur=a; removed=0
    for g0,g1 in gaps:
        if g1-g0>0.7:
            keep.append((cur,g0+0.2)); cur=g1-0.2; removed+=(g1-g0)-0.4
    keep.append((cur,b))
    flt=''.join(f'[0:a]atrim={x:.3f}:{y:.3f},asetpts=PTS-STARTPTS[s{i}];' for i,(x,y) in enumerate(keep))
    flt+=''.join(f'[s{i}]' for i in range(len(keep)))+f'concat=n={len(keep)}:v=0:a=1[o]'
    cut=f'{A}/{n}_cut.wav'
    run(['ffmpeg','-v','error','-y','-i',clean,'-filter_complex',flt,'-map','[o]',cut])
    m=run(['ffmpeg','-i',cut,'-af','loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json','-f','null','-']).stderr
    j=json.loads(m[m.rindex('{'):m.rindex('}')+1])
    fin=f'{A}/{n}.wav'
    run(['ffmpeg','-v','error','-y','-i',cut,'-af',f"loudnorm=I=-16:TP=-1.5:LRA=11:measured_I={j['input_i']}:measured_TP={j['input_tp']}:measured_LRA={j['input_lra']}:measured_thresh={j['input_thresh']}:offset={j['target_offset']}:linear=true,aresample=48000",'-ar','48000',fin])
    d2=float(run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',fin]).stdout)
    m2=run(['ffmpeg','-i',fin,'-af','loudnorm=print_format=json','-f','null','-']).stderr
    j2=json.loads(m2[m2.rindex('{'):m2.rindex('}')+1])
    rep[n]=dict(src=s,orig=round(dur,2),final=round(d2,2),pauses_shortened=sum(1 for g in gaps if g[1]-g[0]>0.7),removed=round(removed,2),I=j2['input_i'],TP=j2['input_tp'])
    print(n,rep[n])
json.dump(rep,open(f'{A}/report.json','w'),indent=1)
