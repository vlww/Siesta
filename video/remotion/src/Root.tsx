import React from "react";
import { Composition } from "remotion";
import { Main, Band, total, s7len, FPS } from "./Video";

export const Root: React.FC = () => (
  <>
    <Composition id="Full" component={Main} durationInFrames={total} fps={FPS} width={1920} height={1080} defaultProps={{ captions: false, music: true }} />
    <Composition id="FullCaptioned" component={Main} durationInFrames={total} fps={FPS} width={1920} height={1080} defaultProps={{ captions: true, music: true }} />
    <Composition id="Band" component={Band} durationInFrames={s7len} fps={FPS} width={1920} height={1080} defaultProps={{ voice: true, hold: 0, captions: true }} />
    <Composition id="BandNoVoice" component={Band} durationInFrames={s7len + FPS} fps={FPS} width={1920} height={1080} defaultProps={{ voice: false, hold: FPS, captions: false }} />
  </>
);
