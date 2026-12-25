import Foundation
import CoreAudio
import AudioToolbox

final class CoreAudioManager {
    private let dspEngine: DSPEngine

    private var tapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var activeIODeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var isRunningInternal: Bool = false
    private var currentSampleRate: Double = 48000.0
    private var scratchL: [Float] = Array(repeating: 0, count: 4096)
    private var scratchR: [Float] = Array(repeating: 0, count: 4096)
    private var outScratchL: [Float] = Array(repeating: 0, count: 4096)
    private var outScratchR: [Float] = Array(repeating: 0, count: 4096)

    private(set) var isUsingTap: Bool = false
    private(set) var lastError: String?
    private(set) var tappedProcessCount: Int = 0
    private(set) var isSpotifyProcessDetected: Bool = false

    init(dspEngine: DSPEngine) {
        self.dspEngine = dspEngine
    }

    deinit {
        stopEngine()
    }

    // MARK: - List Output Devices
    func listOutputDevices() -> [AudioOutputDevice] {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var deviceIDs = Array(repeating: AudioObjectID(0), count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }

        var results: [AudioOutputDevice] = []
        for devID in deviceIDs {
            let outChannels = outputChannelCount(deviceID: devID)
            guard outChannels > 0 else { continue }
            guard let uid = stringProperty(objectID: devID, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(objectID: devID, selector: kAudioObjectPropertyName) else { continue }

            // Hide our own private aggregate device if ever exposed
            if uid.hasPrefix("com.soundstudio.agg.") { continue }

            let transport = uint32Property(objectID: devID, selector: kAudioDevicePropertyTransportType)
            let isBT = (transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE)
            let sampleRate = doubleProperty(objectID: devID, selector: kAudioDevicePropertyNominalSampleRate) ?? 48000.0
            let isBoat = BoatBrandMatcher.isBoat(name)

            results.append(AudioOutputDevice(
                id: devID,
                uid: uid,
                name: name,
                isBluetooth: isBT,
                isBoat: isBoat,
                sampleRate: sampleRate,
                outputChannels: outChannels
            ))
        }

        // Sort: boAt first, then Bluetooth, then alphabetical
        return results.sorted { lhs, rhs in
            if lhs.isBoat != rhs.isBoat { return lhs.isBoat }
            if lhs.isBluetooth != rhs.isBluetooth { return lhs.isBluetooth }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func defaultOutputDeviceID() -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var devID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devID)
        return devID
    }

    @discardableResult
    func setDefaultOutputDevice(deviceID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = deviceID
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &id)
        return status == noErr
    }

    // MARK: - Device Hardware Volume & Mute
    func getDeviceVolume(deviceID: AudioObjectID) -> Float {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address) {
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr {
                return max(0, min(1, volume))
            }
        }
        // Fallback channel 1
        var chAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectHasProperty(deviceID, &chAddress) {
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &chAddress, 0, nil, &size, &volume) == noErr {
                return max(0, min(1, volume))
            }
        }
        return 0.75
    }

    @discardableResult
    func setDeviceVolume(deviceID: AudioObjectID, volume: Float) -> Bool {
        var clamped = max(0, min(1, volume))
        let size = UInt32(MemoryLayout<Float32>.size)

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &address) {
            var settable: DarwinBoolean = false
            AudioObjectIsPropertySettable(deviceID, &address, &settable)
            if settable.boolValue {
                return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &clamped) == noErr
            }
        }

        var ok = false
        for ch: UInt32 in [0, 1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            if AudioObjectHasProperty(deviceID, &chAddr) {
                var settable: DarwinBoolean = false
                AudioObjectIsPropertySettable(deviceID, &chAddr, &settable)
                if settable.boolValue {
                    if AudioObjectSetPropertyData(deviceID, &chAddr, 0, nil, size, &clamped) == noErr {
                        ok = true
                    }
                }
            }
        }
        return ok
    }

    func getDeviceMute(deviceID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr {
            return muted != 0
        }
        return false
    }

    @discardableResult
    func setDeviceMute(deviceID: AudioObjectID, muted: Bool) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
    }

    // MARK: - Inspect Audio Processes (Spotify & Self)
    struct AudioProcessScan {
        var spotifyObjects: [AudioObjectID] = []
        var myObjectID: AudioObjectID?
    }

    func scanAudioProcesses() -> AudioProcessScan {
        var scan = AudioProcessScan()
        let myPID = getpid()

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else {
            isSpotifyProcessDetected = false
            return scan
        }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var objects = Array(repeating: AudioObjectID(0), count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &objects) == noErr else {
            isSpotifyProcessDetected = false
            return scan
        }

        for obj in objects {
            let pid = int32Property(objectID: obj, selector: kAudioProcessPropertyPID)
            if pid == myPID {
                scan.myObjectID = obj
                continue
            }
            if let bundleID = stringProperty(objectID: obj, selector: kAudioProcessPropertyBundleID) {
                let lower = bundleID.lowercased()
                if lower.contains("com.spotify.client") {
                    scan.spotifyObjects.append(obj)
                }
            }
        }

        isSpotifyProcessDetected = !scan.spotifyObjects.isEmpty
        return scan
    }

    // MARK: - Start DSP Engine (Process Tap + Selected Output Speaker, or Output-Only for Demo Beat)
    func startEngine(
        outputDevice: AudioOutputDevice,
        captureMode: AudioCaptureMode,
        outputOnlyDemo: Bool = false
    ) -> Result<String, NSError> {
        stopEngine()
        lastError = nil

        let rate = max(22050.0, outputDevice.sampleRate)
        currentSampleRate = rate
        dspEngine.reconfigure(sampleRate: rate)
        dspEngine.resetState()

        if outputOnlyDemo {
            return startOutputOnly(deviceID: outputDevice.id, deviceName: outputDevice.name)
        }

        let processScan = scanAudioProcesses()

        // Create Process Tap description
        let tapDesc: CATapDescription
        switch captureMode {
        case .spotifyOnly:
            if processScan.spotifyObjects.isEmpty {
                // Fallback gently: try matching Spotify bundle ID on macOS 26+ if available, else explain clearly
                if #available(macOS 26.0, *) {
                    tapDesc = CATapDescription(stereoMixdownOfProcesses: [])
                    tapDesc.bundleIDs = ["com.spotify.client"]
                    tapDesc.isProcessRestoreEnabled = true
                    tappedProcessCount = 1
                } else {
                    let err = NSError(
                        domain: "SoundStudio",
                        code: 1001,
                        userInfo: [NSLocalizedDescriptionKey: "Spotify audio process abhi active nahi mila. Spotify me koi song play karo ya 'All System Audio' mode choose karo."]
                    )
                    lastError = err.localizedDescription
                    return .failure(err)
                }
            } else {
                tapDesc = CATapDescription(stereoMixdownOfProcesses: processScan.spotifyObjects)
                tappedProcessCount = processScan.spotifyObjects.count
            }
        case .systemAudio:
            let excluded: [AudioObjectID] = processScan.myObjectID.map { [$0] } ?? []
            tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: excluded)
            tappedProcessCount = -1 // global
        }

        let tapUUID = UUID()
        tapDesc.name = "Sound Studio DSP Tap"
        tapDesc.uuid = tapUUID
        tapDesc.isPrivate = true
        // Ensure correct mute behavior (Spotify dry signal muted ONLY while DSP is running!)
        tapDesc.muteBehavior = .mutedWhenTapped

        var newTapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &newTapID)
        guard tapStatus == noErr, newTapID != AudioObjectID(kAudioObjectUnknown) else {
            let msg = "System Audio Tap create nahi hua (OSStatus \(tapStatus)). System Settings → Privacy & Security → Screen & System Audio Recording me permission allow karo."
            let err = NSError(domain: "SoundStudio", code: Int(tapStatus), userInfo: [NSLocalizedDescriptionKey: msg])
            lastError = msg
            return .failure(err)
        }
        tapID = newTapID

        // Build private Aggregate Device combining selected output speaker + process tap
        let aggUID = "com.soundstudio.agg.\(UUID().uuidString)"
        let aggDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Sound Studio Engine",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: outputDevice.uid,
            kAudioAggregateDeviceClockDeviceKey: outputDevice.uid,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: outputDevice.uid
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUUID.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var newAggID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDesc as CFDictionary, &newAggID)
        guard aggStatus == noErr, newAggID != AudioObjectID(kAudioObjectUnknown) else {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
            let msg = "Aggregate audio device create nahi hua (OSStatus \(aggStatus)). Speaker reconnect karke try karo."
            let err = NSError(domain: "SoundStudio", code: Int(aggStatus), userInfo: [NSLocalizedDescriptionKey: msg])
            lastError = msg
            return .failure(err)
        }
        aggregateDeviceID = newAggID

        // Query actual aggregate sample rate
        if let actualRate = doubleProperty(objectID: newAggID, selector: kAudioDevicePropertyNominalSampleRate), actualRate > 8000 {
            currentSampleRate = actualRate
            dspEngine.reconfigure(sampleRate: actualRate)
        }

        isUsingTap = true
        let startResult = attachAndStartIOProc(deviceID: newAggID)
        switch startResult {
        case .success:
            let modeLabel = captureMode == .spotifyOnly ? "Spotify Direct Tap" : "System Audio Tap"
            return .success("DSP Active • \(modeLabel) → \(outputDevice.name)")
        case .failure(let err):
            stopEngine()
            lastError = err.localizedDescription
            return .failure(err)
        }
    }

    private func startOutputOnly(deviceID: AudioObjectID, deviceName: String) -> Result<String, NSError> {
        isUsingTap = false
        tappedProcessCount = 0
        let res = attachAndStartIOProc(deviceID: deviceID)
        switch res {
        case .success:
            return .success("Demo Beat Active → \(deviceName)")
        case .failure(let err):
            stopEngine()
            lastError = err.localizedDescription
            return .failure(err)
        }
    }

    private func attachAndStartIOProc(deviceID: AudioObjectID) -> Result<Void, NSError> {
        var newProcID: AudioDeviceIOProcID?
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let createStatus = AudioDeviceCreateIOProcID(deviceID, { (
            _,
            _,
            inInputData,
            _,
            outOutputData,
            _,
            inClientData
        ) -> OSStatus in
            guard let clientData = inClientData else { return noErr }
            let manager = Unmanaged<CoreAudioManager>.fromOpaque(clientData).takeUnretainedValue()
            manager.handleIOCallback(inInputData: inInputData, outOutputData: outOutputData)
            return noErr
        }, selfPtr, &newProcID)

        guard createStatus == noErr, let procID = newProcID else {
            return .failure(NSError(
                domain: "SoundStudio",
                code: Int(createStatus),
                userInfo: [NSLocalizedDescriptionKey: "Audio IO callback create nahi hua (OSStatus \(createStatus))."]
            ))
        }

        ioProcID = procID
        activeIODeviceID = deviceID

        let startStatus = AudioDeviceStart(deviceID, procID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(deviceID, procID)
            ioProcID = nil
            activeIODeviceID = AudioObjectID(kAudioObjectUnknown)
            return .failure(NSError(
                domain: "SoundStudio",
                code: Int(startStatus),
                userInfo: [NSLocalizedDescriptionKey: "Audio device start nahi hua (OSStatus \(startStatus))."]
            ))
        }

        isRunningInternal = true
        return .success(())
    }

    func stopEngine() {
        if activeIODeviceID != AudioObjectID(kAudioObjectUnknown), let procID = ioProcID {
            AudioDeviceStop(activeIODeviceID, procID)
            AudioDeviceDestroyIOProcID(activeIODeviceID, procID)
        }
        ioProcID = nil
        activeIODeviceID = AudioObjectID(kAudioObjectUnknown)

        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        }

        if tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }

        isRunningInternal = false
        isUsingTap = false
        tappedProcessCount = 0
    }

    var isRunning: Bool { isRunningInternal }

    // MARK: - Real-Time Audio Callback (Zero-Allocation)
    private func handleIOCallback(
        inInputData: UnsafePointer<AudioBufferList>?,
        outOutputData: UnsafeMutablePointer<AudioBufferList>?
    ) {
        guard let outListPtr = outOutputData else { return }
        let outABL = UnsafeMutableAudioBufferListPointer(outListPtr)
        guard outABL.count > 0, let firstOutData = outABL[0].mData else { return }

        let firstOutCh = max(1, Int(outABL[0].mNumberChannels))
        let outBytes = Int(outABL[0].mDataByteSize)
        let floatSize = MemoryLayout<Float>.size
        let frameCount = min(4096, outBytes / (floatSize * firstOutCh))
        guard frameCount > 0 else { return }

        // Decode input buffers into non-interleaved scratchL/scratchR (or zeros if no input tap)
        var hasInput = false
        if let inListPtr = inInputData {
            let inABL = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inListPtr))
            if inABL.count >= 2, let ptrL = inABL[0].mData, let ptrR = inABL[1].mData {
                let inFrames = min(frameCount, Int(inABL[0].mDataByteSize) / max(1, floatSize * Int(max(1, inABL[0].mNumberChannels))))
                let srcL = ptrL.assumingMemoryBound(to: Float.self)
                let srcR = ptrR.assumingMemoryBound(to: Float.self)
                scratchL.withUnsafeMutableBufferPointer { dstL in
                    scratchR.withUnsafeMutableBufferPointer { dstR in
                        for i in 0..<inFrames {
                            dstL[i] = srcL[i]
                            dstR[i] = srcR[i]
                        }
                        if inFrames < frameCount {
                            for i in inFrames..<frameCount { dstL[i] = 0; dstR[i] = 0 }
                        }
                    }
                }
                hasInput = true
            } else if inABL.count == 1, let ptr = inABL[0].mData {
                let inCh = Int(inABL[0].mNumberChannels)
                let src = ptr.assumingMemoryBound(to: Float.self)
                let inFrames = min(frameCount, Int(inABL[0].mDataByteSize) / max(1, floatSize * max(1, inCh)))
                scratchL.withUnsafeMutableBufferPointer { dstL in
                    scratchR.withUnsafeMutableBufferPointer { dstR in
                        if inCh >= 2 {
                            for i in 0..<inFrames {
                                dstL[i] = src[i * inCh]
                                dstR[i] = src[i * inCh + 1]
                            }
                        } else {
                            for i in 0..<inFrames {
                                dstL[i] = src[i]
                                dstR[i] = src[i]
                            }
                        }
                        if inFrames < frameCount {
                            for i in inFrames..<frameCount { dstL[i] = 0; dstR[i] = 0 }
                        }
                    }
                }
                hasInput = true
            }
        }

        // Run real-time stereo DSP engine
        outScratchL.withUnsafeMutableBufferPointer { outBufL in
            outScratchR.withUnsafeMutableBufferPointer { outBufR in
                if hasInput {
                    scratchL.withUnsafeBufferPointer { inBufL in
                        scratchR.withUnsafeBufferPointer { inBufR in
                            dspEngine.process(
                                inL: inBufL.baseAddress,
                                inR: inBufR.baseAddress,
                                outL: outBufL.baseAddress!,
                                outR: outBufR.baseAddress!,
                                frameCount: frameCount
                            )
                        }
                    }
                } else {
                    dspEngine.process(
                        inL: nil,
                        inR: nil,
                        outL: outBufL.baseAddress!,
                        outR: outBufR.baseAddress!,
                        frameCount: frameCount
                    )
                }

                // Write processed audio to output hardware buffers (handle both interleaved & non-interleaved)
                if outABL.count >= 2, let outPtrL = outABL[0].mData, let outPtrR = outABL[1].mData {
                    let dstL = outPtrL.assumingMemoryBound(to: Float.self)
                    let dstR = outPtrR.assumingMemoryBound(to: Float.self)
                    for i in 0..<frameCount {
                        dstL[i] = outBufL[i]
                        dstR[i] = outBufR[i]
                    }
                    // Zero any extra channels (surround interfaces)
                    if outABL.count > 2 {
                        for idx in 2..<outABL.count {
                            if let extraPtr = outABL[idx].mData {
                                memset(extraPtr, 0, Int(outABL[idx].mDataByteSize))
                            }
                        }
                    }
                } else {
                    let dst = firstOutData.assumingMemoryBound(to: Float.self)
                    if firstOutCh >= 2 {
                        for i in 0..<frameCount {
                            dst[i * firstOutCh] = outBufL[i]
                            dst[i * firstOutCh + 1] = outBufR[i]
                            if firstOutCh > 2 {
                                for c in 2..<firstOutCh {
                                    dst[i * firstOutCh + c] = 0
                                }
                            }
                        }
                    } else {
                        for i in 0..<frameCount {
                            dst[i] = 0.5 * (outBufL[i] + outBufR[i])
                        }
                    }
                }
            }
        }
    }

    // MARK: - CoreAudio Property Helpers
    private func outputChannelCount(deviceID: AudioObjectID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        let listPtr = raw.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, listPtr) == noErr else { return 0 }
        let abl = UnsafeMutableAudioBufferListPointer(listPtr)
        return abl.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func stringProperty(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &address) else { return nil }
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &cfStr) == noErr,
              let value = cfStr?.takeRetainedValue() else {
            return nil
        }
        return value as String
    }

    private func uint32Property(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32 {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &address) else { return 0 }
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &val)
        return val
    }

    private func int32Property(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> Int32 {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &address) else { return -1 }
        var val: Int32 = -1
        var size = UInt32(MemoryLayout<Int32>.size)
        AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &val)
        return val
    }

    private func doubleProperty(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &address) else { return nil }
        var val: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &val) == noErr else { return nil }
        return val
    }
}
