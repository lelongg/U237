window.u237Voice = (() => {
  const ua = navigator.userAgent;
  const useMediaElement = /Chrome\//.test(ua) && !/iPhone|iPad/.test(ua);
  const peers = new Map();
  const outbox = [];
  let config = { iceServers: [] };
  let stream = null;
  let mic = 'off';
  let transmitting = true;
  let muted = false;
  let ctx = null;

  function post(to, kind, data) {
    outbox.push({ to, kind, data: JSON.stringify(data) });
  }

  function audioContext() {
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    return ctx;
  }

  function unlock() {
    if (ctx && ctx.state !== 'running') ctx.resume();
    for (const p of peers.values()) {
      if (p.audio && p.audio.paused) p.audio.play().catch(() => {});
    }
  }

  function applyTrack() {
    if (!stream) return;
    for (const t of stream.getAudioTracks()) t.enabled = transmitting && !muted;
  }

  function attach(id, remote) {
    const p = peers.get(id);
    if (!p || p.audio) return;
    p.audio = new Audio();
    p.audio.autoplay = true;
    p.audio.srcObject = remote;
    if (useMediaElement) {
      p.audio.volume = p.gain;
    } else {
      p.audio.muted = true;
      const c = audioContext();
      p.source = c.createMediaStreamSource(remote);
      p.gainNode = c.createGain();
      p.panNode = c.createStereoPanner();
      p.source.connect(p.gainNode).connect(p.panNode).connect(c.destination);
      p.gainNode.gain.value = p.gain;
    }
    p.audio.play().catch(() => {});
  }

  function connect(id, initiator) {
    if (peers.has(id)) return peers.get(id);
    const pc = new RTCPeerConnection(config);
    const p = { pc, audio: null, gain: 0, pan: 0, pending: [], initiator };
    peers.set(id, p);
    if (stream) {
      for (const t of stream.getAudioTracks()) pc.addTrack(t, stream);
    } else if (initiator) {
      pc.addTransceiver('audio', { direction: 'recvonly' });
    }
    pc.onicecandidate = (e) => {
      if (e.candidate) post(id, 'ice', e.candidate.toJSON());
    };
    pc.ontrack = (e) => attach(id, e.streams[0] || new MediaStream([e.track]));
    if (initiator) {
      pc.createOffer()
        .then((o) => pc.setLocalDescription(o))
        .then(() => post(id, 'offer', pc.localDescription.toJSON()))
        .catch((err) => console.warn('voice: offer to', id, 'failed', err));
    }
    return p;
  }

  function close(id) {
    const p = peers.get(id);
    if (!p) return;
    p.pc.close();
    if (p.audio) {
      p.audio.pause();
      p.audio.srcObject = null;
    }
    if (p.source) p.source.disconnect();
    peers.delete(id);
  }

  async function flushIce(p) {
    for (const c of p.pending.splice(0)) await p.pc.addIceCandidate(c).catch(() => {});
  }

  async function receive(from, kind, json) {
    const data = JSON.parse(json);
    if (kind === 'offer') {
      const p = connect(from, false);
      await p.pc.setRemoteDescription(data);
      await flushIce(p);
      await p.pc.setLocalDescription(await p.pc.createAnswer());
      post(from, 'answer', p.pc.localDescription.toJSON());
    } else if (kind === 'answer') {
      const p = peers.get(from);
      if (!p) return;
      await p.pc.setRemoteDescription(data);
      await flushIce(p);
    } else if (kind === 'ice') {
      const p = peers.get(from);
      if (!p) return;
      if (p.pc.remoteDescription) await p.pc.addIceCandidate(data).catch(() => {});
      else p.pending.push(data);
    }
  }

  return {
    start(configJson) {
      config = JSON.parse(configJson);
      if (mic !== 'off') return;
      mic = 'asking';
      document.addEventListener('pointerdown', unlock, true);
      document.addEventListener('keydown', unlock, true);
      if (!useMediaElement) audioContext();
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        mic = 'unsupported';
        return;
      }
      navigator.mediaDevices
        .getUserMedia({
          audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
          video: false,
        })
        .then((s) => {
          stream = s;
          mic = 'on';
          applyTrack();
        })
        .catch((err) => {
          mic = 'denied';
          console.warn('voice: microphone refused', err && err.name);
        });
    },
    micState() {
      return mic;
    },
    setPeers(json) {
      const wanted = new Set(JSON.parse(json).ids);
      const me = JSON.parse(json).me;
      for (const id of [...peers.keys()]) if (!wanted.has(id)) close(id);
      for (const id of wanted) if (id !== me && me < id) connect(id, true);
    },
    receive(from, kind, json) {
      receive(from, kind, json).catch((err) => console.warn('voice: signal from', from, err));
    },
    takeOutbox() {
      return JSON.stringify(outbox.splice(0));
    },
    setMix(json) {
      const mix = JSON.parse(json);
      for (const [key, p] of peers) {
        const m = mix[key] || { gain: 0, pan: 0 };
        p.gain = Math.max(0, Math.min(1, m.gain));
        p.pan = Math.max(-1, Math.min(1, m.pan));
        if (p.gainNode) {
          const t = audioContext().currentTime;
          p.gainNode.gain.setTargetAtTime(p.gain, t, 0.05);
          p.panNode.pan.setTargetAtTime(p.pan, t, 0.05);
        } else if (p.audio) {
          p.audio.volume = p.gain;
        }
      }
    },
    setTransmitting(on, isMuted) {
      transmitting = on;
      muted = isMuted;
      applyTrack();
    },
    closeAll() {
      for (const id of [...peers.keys()]) close(id);
    },
    stats() {
      const out = { mic, transmitting: transmitting && !muted, mediaElement: useMediaElement, peers: {} };
      for (const [id, p] of peers) {
        p.pc.getStats().then((report) => {
          report.forEach((r) => {
            if (r.type === 'inbound-rtp' && r.kind === 'audio') p.energy = r.totalAudioEnergy || 0;
          });
        });
        out.peers[id] = {
          energy: p.energy || 0,
          state: p.pc.connectionState,
          receiving: !!p.audio,
          gain: p.gain,
          pan: p.pan,
          volume: p.audio ? (useMediaElement ? p.audio.volume : p.gainNode.gain.value) : null,
        };
      }
      return JSON.stringify(out);
    },
  };
})();
