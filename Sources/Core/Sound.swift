import AudioToolbox
import AVFoundation
import CoreAudio

/// The card's sound, played through whatever output the person has chosen in the system, and never changing that device.
final class Sound {
  private let engine = AVAudioEngine()
  private var node: AVAudioSourceNode?, core: OpaquePointer?, inRate = 0.0, relabel = false, watch: NSObjectProtocol?, scratch: [Float] = []
  private let gate = DispatchQueue(label: "sound")
  struct Settings { var volume: Float = 1, muted = false, swapSides = false
    /// Silent tests still run the whole path.
    var silentOutput = false
    /// True when a lone 96 kHz channel is really 48 kHz stereo.
    var mislabelled: (Int, Double) -> Bool = { _, _ in false } }
  // Everything below is touched on `gate` only.
  private var wish = Settings(), heardSomething = false, loudest: Float = 0, pieces = 0, moving = 0, movedEver = 0, depth = 0, format = "", hold = 0.0
  func change(_ f: @escaping (inout Settings) -> Void) { gate.async { [self] in f(&wish); if let core { sc_sound_volume(core, loudness) } } }
  private var loudness: Float { wish.muted ? 0 : curve(wish.volume) }
  private func curve(_ v: Float) -> Float { v * v } // even steps to the ear

  init() {
    watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in // headphones plugged in, output changed
      guard let self else { return }; self.gate.async { if self.inRate > 0 { self.open(self.inRate) } } }
  }
  deinit { if let watch { NotificationCenter.default.removeObserver(watch) }; engine.stop(); sc_sound_free(core) }

  private func open(_ rate: Double) {
    engine.stop(); if let node { engine.detach(node) }; let old = core; core = nil; node = nil
    let out = engine.outputNode.outputFormat(forBus: 0); inRate = rate
    guard out.sampleRate > 0, out.channelCount > 0, let f = AVAudioFormat(standardFormatWithSampleRate: out.sampleRate, channels: 2), let c = sc_sound_new(rate, out.sampleRate) else { sc_sound_free(old); return }
    sc_sound_volume(c, loudness); sc_sound_hold(c, hold)
    let n = AVAudioSourceNode(format: f) { _, _, count, list in
      let b = UnsafeMutableAudioBufferListPointer(list); guard b.count > 1, let l = b[0].mData, let r = b[1].mData else { return noErr }
      sc_sound_read(c, l.assumingMemoryBound(to: Float.self), r.assumingMemoryBound(to: Float.self), Int32(count)); return noErr }
    engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: f); engine.mainMixerNode.outputVolume = wish.silentOutput ? 0 : 1
    engine.prepare(); do { try engine.start(); node = n; core = c } catch { Log.write("sound output: \(error.localizedDescription)"); sc_sound_free(c) }
    sc_sound_free(old)
  }
  func stop() { gate.async { [self] in engine.stop(); if let node { engine.detach(node) }; sc_sound_free(core); core = nil; node = nil; inRate = 0; heardSomething = false; movedEver = 0; format = ""; depth = 0 } }

  /// Keeps sound with the picture. Bluetooth headphones are already later than the picture; nothing is added then.
  func follow(pictureDelay ms: Double) { gate.async { [self] in
    let out = (engine.outputNode.presentationLatency + engine.outputNode.auAudioUnit.latency) * 1000, want = max(0, min(80, ms - out)); guard abs(want - hold) > 4 else { return }
    hold = want; if let core { sc_sound_hold(core, want) } } }
  struct State { var core: SCSoundState, outputMs: Double, heard: Bool, format: String }
  var state: State { gate.sync { State(core: core.map { sc_sound_state($0) } ?? SCSoundState(), outputMs: engine.outputNode.presentationLatency * 1000, heard: heardSomething, format: format) } }
  /// Since the last call: the widest swing, how many pieces came, and how many moved. A card without sound may send zeros
  /// or any other fixed number, so only movement counts as sound.
  func listen() -> (swing: Float, pieces: Int, moving: Int) { gate.sync { defer { loudest = 0; pieces = 0; moving = 0 }; return (loudest, pieces, moving) } }

  /// Any PCM a card can send: 16, 24 or 32 bit, float, planar or not, one to eight channels.
  func feed(_ list: UnsafeMutableAudioBufferListPointer, _ d: AudioStreamBasicDescription, frames: Int) { gate.sync { accept(list, d, frames) } }
  private func accept(_ list: UnsafeMutableAudioBufferListPointer, _ d: AudioStreamBasicDescription, _ frames: Int) {
    let channels = Int(d.mChannelsPerFrame), planar = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0, float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0, bits = Int(d.mBitsPerChannel)
    guard d.mFormatID == kAudioFormatLinearPCM, channels > 0, frames > 0, d.mFormatFlags & kAudioFormatFlagIsBigEndian == 0, d.mSampleRate >= 8000, d.mSampleRate <= 384_000, channels <= 64, frames <= 1 << 20, list.count >= (planar ? channels : 1) else { return }
    let bytes = max(1, planar ? Int(d.mBytesPerFrame) : Int(d.mBytesPerFrame) / channels)
    // Trust the memory that is really there, not the count that was announced.
    let real = min(frames, planar ? list.prefix(channels).map { Int($0.mDataByteSize) / bytes }.min() ?? 0 : Int(list[0].mDataByteSize) / (bytes * channels)); guard real > 1 else { return }
    func read(_ ch: Int, _ i: Int) -> Float {
      let b = planar ? list[ch] : list[0]; guard let base = b.mData else { return 0 }
      let p = base + (planar ? i * bytes : (i * channels + ch) * bytes)
      if float { return bits == 64 ? Float(p.loadUnaligned(as: Double.self)) : p.loadUnaligned(as: Float.self) }
      switch bytes {
      case 2: return Float(p.loadUnaligned(as: Int16.self)) / 32768
      case 3: return Float((Int32(p.load(fromByteOffset: 2, as: Int8.self)) << 16) | (Int32(p.load(fromByteOffset: 1, as: UInt8.self)) << 8) | Int32(p.load(as: UInt8.self))) / 8_388_608
      case 4: let v = p.loadUnaligned(as: Int32.self); return bits == 24 && d.mFormatFlags & kAudioFormatFlagIsAlignedHigh == 0 ? Float(v) / 8_388_608 : Float(v) / 2_147_483_648
      default: return 0 }
    }
    let pairs = wish.mislabelled(channels, d.mSampleRate), n = pairs ? real / 2 : real; if scratch.count < n * 2 { scratch = [Float](repeating: 0, count: n * 2) }
    var top: Float = -9, bottom: Float = 9, topR: Float = -9, bottomR: Float = 9
    for i in 0..<n {
      var l: Float, r: Float
      if pairs { l = read(0, 2 * i + 1); r = read(0, 2 * i) }                 // the card also sends right before left
      else if channels == 1 { l = read(0, i); r = l }
      else if channels == 6 || channels == 8 {                                  // surround: centre and rears at -3 dB, no bass channel
        let c = read(2, i) * 0.7071; l = read(0, i) + c; r = read(1, i) + c
        for s in stride(from: 4, to: channels, by: 2) { l += read(s, i) * 0.7071; r += read(s + 1, i) * 0.7071 }; l *= 0.6; r *= 0.6
      } else { l = read(0, i); r = read(1, i) }                                 // 4 channels: AVerMedia repeats 1-2 on 3-4, with crackle
      if wish.swapSides { swap(&l, &r) }
      scratch[2 * i] = l; scratch[2 * i + 1] = r; top = max(top, l); bottom = min(bottom, l); topR = max(topR, r); bottomR = min(bottomR, r)
    }
    let swing = max(top - bottom, topR - bottomR); loudest = max(loudest, swing); pieces += 1
    if swing > 0.0005 { moving += 1; movedEver += 1; if movedEver >= 5 { heardSomething = true } } // one step from level to level is not sound
    let rate = pairs ? d.mSampleRate / 2 : d.mSampleRate
    if bits != depth { depth = bits; format = "\(channels) ch, \(Int(d.mSampleRate)) Hz, \(bits) bit" } // macOS may change it after the first piece
    if rate != inRate || core == nil { format = "\(channels) ch, \(Int(d.mSampleRate)) Hz, \(bits) bit"; Log.write("sound arrives as \(format), flags \(d.mFormatFlags), \(d.mBytesPerFrame) bytes a frame; \(frames) frames in \(list.map { Int($0.mDataByteSize) }) bytes"); open(rate) }
    if let core { scratch.withUnsafeBufferPointer { sc_sound_write(core, $0.baseAddress!, $0.baseAddress! + 1, 2, Int32(n)) } }
  }
}
