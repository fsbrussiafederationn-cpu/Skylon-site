import assert from 'node:assert/strict';
import test from 'node:test';
import { bandLevel, bassEnergy, followLevel } from '../web/music-spectrum.js';

test('bass energy isolates the low frequency range',()=>{
  const hz=48000/2048;
  const samples=new Uint8Array(1024);
  assert.equal(bassEnergy(samples,hz),0);
  samples[Math.round(4000/hz)]=255;
  assert.equal(bassEnergy(samples,hz),0);
  assert.equal(bandLevel(samples,hz,4000),1);
  assert.equal(bandLevel(samples,hz,72),0);

  samples[Math.round(72/hz)]=255;
  const low=bassEnergy(samples,hz);
  assert.ok(low>.45 && low<=1);
  assert.equal(bandLevel(samples,hz,72),1);
});

test('level envelope responds quickly and decays smoothly across frame rates',()=>{
  const pulse=followLevel(0,1,.04);
  assert.ok(pulse>.6 && pulse<1);
  const decay=followLevel(pulse,0,.04);
  assert.ok(decay>pulse*.7 && decay<pulse);
  const twoFrames=followLevel(followLevel(0,1,.02),1,.02);
  assert.ok(Math.abs(twoFrames-pulse)<1e-10);
  assert.ok(followLevel(pulse,0,1)<.01);
});
