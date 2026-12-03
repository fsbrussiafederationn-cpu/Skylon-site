import assert from 'node:assert/strict';
import test from 'node:test';
import {
  circuitPorts, circuitSizes, directions, hintCircuit, isAvailableCircuitDay, makeCircuit, moscowDay,
  recentDays, recordCircuit, restartCircuit, restoreProgress, rotatePorts, traceCircuit,
  turnCircuit, undoCircuit
} from '../web/light-circuit-core.js';

test('daily boards and weekly archive follow midnight in Moscow', () => {
  assert.equal(moscowDay(new Date('2026-12-03T20:59:59Z')), '2026-12-03');
  assert.equal(moscowDay(new Date('2026-12-03T21:00:00Z')), '2026-12-04');
  assert.deepEqual(recentDays('2027-01-03'), [
    '2027-01-03','2027-01-02','2027-01-01','2026-12-31','2026-12-30','2026-12-29','2026-12-28'
  ]);
  assert.deepEqual(makeCircuit(5,'day:2026-12-03'),makeCircuit(5,'day:2026-12-03'));
  assert.notDeepEqual(makeCircuit(5,'day:2026-12-03').initial,makeCircuit(5,'day:2026-12-04').initial);
  assert.equal(isAvailableCircuitDay('2026-12-04','2026-12-03'),false);
  assert.equal(isAvailableCircuitDay('2026-02-29','2026-12-03'),false);
  assert.equal(isAvailableCircuitDay('2026-11-02','2026-12-03'),true);
});

test('generated boards are unsolved, keep their shapes, and have a connected solution', () => {
  for (const size of circuitSizes) {
    for (let seed=0; seed<100; seed++) {
      const board=makeCircuit(size,'test:'+seed);
      assert.equal(board.initial.length,size*size);
      assert.equal(new Set(board.order).size,size*size);
      assert.equal(board.initial[board.source],board.solved[board.source]);
      assert.equal(traceCircuit(board,board.initial).complete,false);
      assert.equal(traceCircuit(board,board.solved).complete,true);
      assert.equal(board.solved.reduce((sum,mask) => sum+directions.filter(direction => mask & direction.bit).length,0),
        2*(size*size-1));
      for (const [i,mask] of board.initial.entries()) {
        assert.ok([0,1,2,3].some(step => rotatePorts(mask,step)===board.solved[i]));
      }
      const progress=restoreProgress(board);
      while (hintCircuit(board,progress)!==null) {}
      assert.ok(progress.hints>0 && progress.hints<size*size);
      assert.equal(traceCircuit(board,circuitPorts(board,progress.turns)).complete,true);
    }
  }
});

test('a tile only receives power over matching ports', () => {
  const board={size:2,source:0};
  const match=traceCircuit(board,[2,8,2,8]);
  assert.deepEqual([...match.powered],[0,1]);
  assert.deepEqual(match.distance,[0,1,-1,-1]);
  assert.equal(match.complete,false);
  const gap=traceCircuit(board,[2,2,0,0]);
  assert.deepEqual([...gap.powered],[0]);
  assert.deepEqual(gap.leaks,[2,0,0,0]);
  const outer=traceCircuit(board,[1,8,0,0]);
  assert.deepEqual(outer.leaks,[1,0,0,0]);
});

test('rotation and undo preserve board shape, counts, and the locked source', () => {
  const board=makeCircuit(4,'practice:sample');
  const progress=restoreProgress(board);
  const cell=board.order.find(i=>i!==board.source && rotatePorts(board.initial[i])!==board.initial[i]);
  assert.equal(turnCircuit(board,progress,board.source),false);
  assert.equal(turnCircuit(board,progress,99),false);
  assert.equal(turnCircuit(board,progress,cell),true);
  assert.equal(progress.moves,1);
  assert.equal(circuitPorts(board,progress.turns)[cell],rotatePorts(board.initial[cell]));
  const restored=restoreProgress(board,JSON.parse(JSON.stringify(progress)));
  assert.equal(undoCircuit(restored),true);
  assert.equal(restored.moves,0);
  assert.deepEqual(circuitPorts(board,restored.turns),board.initial);
  assert.equal(undoCircuit(restored),false);
  assert.notEqual(hintCircuit(board,restored),null);
  assert.equal(restored.hints,1);
  assert.equal(undoCircuit(restored),true);
  assert.equal(restored.hints,0);
});

test('invalid saved turns and undo records recover while keeping a validated best', () => {
  const board=makeCircuit(6,'practice:large');
  const progress=restoreProgress(board,{
    turns:[1,2],moves:-1,hints:22,elapsed:Infinity,best:{moves:18,hints:0,elapsed:30010}
  });
  assert.equal(progress.moves,0);
  assert.equal(progress.elapsed,0);
  assert.deepEqual(progress.best,{moves:18,hints:0,elapsed:30010});
  const corruption={...progress,past:[[board.source,2,0]],moves:1};
  assert.deepEqual(restoreProgress(board,corruption).past,[]);
  assert.deepEqual(circuitPorts(board,progress.turns),board.initial);
});

test('a restart can be restored after reloading, with the timer, hints and record intact', () => {
  const board=makeCircuit(5,'day:2026-12-03');
  const before=restoreProgress(board);
  while (hintCircuit(board,before)!==null) {}
  before.elapsed=19_350;
  recordCircuit(before,before.elapsed);

  const restarted=restartCircuit(board,before);
  assert.equal(restarted.moves,0);
  assert.equal(restarted.elapsed,0);
  assert.deepEqual(restarted.best,before.best);
  assert.deepEqual(circuitPorts(board,restarted.turns),board.initial);

  const reloaded=restoreProgress(board,JSON.parse(JSON.stringify(restarted)));
  assert.equal(undoCircuit(reloaded),true);
  assert.deepEqual(reloaded,before);
  assert.equal(traceCircuit(board,circuitPorts(board,reloaded.turns)).complete,true);
  assert.equal(undoCircuit(reloaded),true);
  assert.equal(traceCircuit(board,circuitPorts(board,reloaded.turns)).complete,false);
  assert.deepEqual(reloaded.best,before.best);
});

test('only the next real move discards restart recovery, and a corrupt backup is ignored', () => {
  const board=makeCircuit(4,'practice:restart');
  const start=restoreProgress(board);
  const first=hintCircuit(board,start);
  const restarted=restartCircuit(board,start);
  assert.equal(turnCircuit(board,restarted,board.source),false);
  assert.ok(restarted.restart);
  assert.equal(turnCircuit(board,restarted,first),true);
  assert.equal(restarted.restart,null);
  assert.equal(undoCircuit(restarted),true);
  assert.equal(undoCircuit(restarted),false);
  const invalid=restoreProgress(board,{...restarted,restart:{...start,turns:[2]}});
  assert.equal(invalid.restart,null);
});

test('personal records favor fewer hints, then fewer moves, then time', () => {
  const progress={best:null,hints:1,moves:5};
  assert.equal(recordCircuit(progress,1000),true);
  progress.hints=0;
  progress.moves=8;
  assert.equal(recordCircuit(progress,7000),true);
  progress.moves=9;
  assert.equal(recordCircuit(progress,6000),false);
  progress.moves=8;
  assert.equal(recordCircuit(progress,8000),false);
  assert.equal(recordCircuit(progress,6000),true);
  assert.deepEqual(progress.best,{hints:0,moves:8,elapsed:6000});
});
