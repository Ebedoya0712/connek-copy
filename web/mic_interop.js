let _micStream;
let _audioCtx;
let _processor;

window.requestConnekMicPermission = async function() {
  try {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true }, video: false });
    stream.getTracks().forEach(t => t.stop());
    return true;
  } catch(e) {
    console.warn("Microphone permission denied:", e);
    return false;
  }
};

window.startConnekMic = async function(sampleRate) {
  try {
    _micStream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true }, video: false });
    _audioCtx = new (window.AudioContext || window.webkitAudioContext)({ sampleRate: sampleRate });
    const source = _audioCtx.createMediaStreamSource(_micStream);
    _processor = _audioCtx.createScriptProcessor(4096, 1, 1);
    
    _processor.onaudioprocess = function(e) {
      const inputData = e.inputBuffer.getChannelData(0);
      const pcm16 = new Int16Array(inputData.length);
      for (let i = 0; i < inputData.length; i++) {
        let s = Math.max(-1, Math.min(1, inputData[i]));
        pcm16[i] = s < 0 ? s * 0x8000 : s * 0x7FFF;
      }
      if (window.onConnekAudioData) {
        window.onConnekAudioData(new Uint8Array(pcm16.buffer));
      }
    };
    source.connect(_processor);
    // Connect to destination to run the processor (muted so it doesn't playback mic)
    _processor.connect(_audioCtx.destination);
    
    return true;
  } catch(e) {
    console.error("ConnekMic Error:", e);
    return false;
  }
};

window.stopConnekMic = function() {
  if (_processor) { _processor.disconnect(); _processor = null; }
  if (_audioCtx) { _audioCtx.close(); _audioCtx = null; }
  if (_micStream) { _micStream.getTracks().forEach(t => t.stop()); _micStream = null; }
  window.onConnekAudioData = null;
};

// PCM Player implementation for Web
let _outCtx;
let _nextTime = 0;

window.openConnekPcm = async function(sampleRate) {
  _outCtx = new (window.AudioContext || window.webkitAudioContext)({ sampleRate: sampleRate });
  if (_outCtx.state === 'suspended') {
    await _outCtx.resume();
  }
  _nextTime = _outCtx.currentTime;
};

window.feedConnekPcm = function(pcm16Data) {
  if (!_outCtx) return;
  
  const int16Array = new Int16Array(pcm16Data.buffer, pcm16Data.byteOffset, pcm16Data.byteLength / 2);
  const float32Array = new Float32Array(int16Array.length);
  for (let i = 0; i < int16Array.length; i++) {
    float32Array[i] = int16Array[i] / 32768.0;
  }
  
  const buffer = _outCtx.createBuffer(1, float32Array.length, _outCtx.sampleRate);
  buffer.copyToChannel(float32Array, 0);
  
  const source = _outCtx.createBufferSource();
  source.buffer = buffer;
  source.connect(_outCtx.destination);
  
  if (_nextTime < _outCtx.currentTime) {
      _nextTime = _outCtx.currentTime;
  }
  source.start(_nextTime);
  _nextTime += buffer.duration;
};

window.flushConnekPcm = function() {
  if (_outCtx) {
    _outCtx.close();
    _outCtx = new (window.AudioContext || window.webkitAudioContext)({ sampleRate: 16000 });
    _outCtx.resume();
    _nextTime = _outCtx.currentTime;
  }
};

window.closeConnekPcm = function() {
  if (_outCtx) {
    _outCtx.close();
    _outCtx = null;
  }
};

window.isConnekBluetoothConnected = async function() {
  return false;
};
