import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'backend_config.dart';

class EmotionSessionResult {
  EmotionSessionResult({
    required this.vector,
    required this.dominantEmotion,
    required this.framesWithFace,
    required this.totalFramesProcessed,
    required this.noFaceDetected,
    required this.durationSeconds,
  });

  final Map<String, double> vector;
  final String dominantEmotion;
  final int framesWithFace;
  final int totalFramesProcessed;
  final bool noFaceDetected;
  final int durationSeconds;

  Map<String, dynamic> toPayload({
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
    required String captureId,
  }) {
    return {
      'userId': userId,
      'sessionId': sessionId,
      'questionId': questionId,
      'trigger': trigger,
      'captureId': captureId,
      'vector': vector,
      'dominantEmotion': dominantEmotion,
      'framesWithFace': framesWithFace,
      'totalFramesProcessed': totalFramesProcessed,
      'noFaceDetected': noFaceDetected,
      'durationSeconds': durationSeconds,
    };
  }
}

class EmotionDetectionService {
  EmotionDetectionService._();

  static final EmotionDetectionService instance = EmotionDetectionService._();

  static const int _sessionDurationSeconds = 5;
  static const int _modelInputSize = 224;
  // 7-class on-device FER rarely exceeds ~0.4 on phone selfies; 0.25 keeps
  // real predictions while still dropping near-random frames.
  static const double _confidenceThreshold = 0.25;
  static const double _minimumFaceSizePx = 80.0;
  // Capture crops cheaply during the 5s window, then classify after the camera
  // closes. _maxStoredCrops bounds memory; _maxInferenceCrops bounds the
  // post-capture wait (each inference is ~2s on the float32 model).
  static const int _maxStoredCrops = 40;
  static const int _maxInferenceCrops = 10;
  static const String _modelAssetPath = 'assets/models/emotion_vit_int8.tflite';
  static const String _labelsAssetPath = 'assets/models/emotion_labels.txt';
  static const String triggerQuestionShown = 'question_shown';
  static const String triggerAnswerSubmitted = 'answer_submitted';
  static const String triggerResultShownCorrect = 'result_shown_correct';
  static const String triggerResultShownIncorrect = 'result_shown_incorrect';

  final StreamController<String> _logController =
      StreamController<String>.broadcast();

  Stream<String> get logs => _logController.stream;

  Interpreter? _interpreter;
  IsolateInterpreter? _isolateInterpreter; // runs inference off the UI isolate
  List<String> _labels = const [];
  CameraController? _cameraController;
  FaceDetector? _faceDetector;
  bool _modelLoaded = false;
  Completer<void>? _completer;

  bool _sessionRunning = false;
  bool _processingFrame = false;
  bool _isStopping = false;
  EmotionSessionResult? _lastResult;
  // Incremented for every capture so a stale capture's cleanup cannot stop a
  // newer one (happens when the user answers before the question-shown capture
  // finishes its 5 seconds).
  int _sessionGeneration = 0;

  bool get isSessionRunning => _sessionRunning;
  EmotionSessionResult? get lastResult => _lastResult;

  void startSession({
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
  }) {
    unawaited(
      _startSessionAsync(
        userId: userId,
        sessionId: sessionId,
        questionId: questionId,
        trigger: trigger,
      ),
    );
  }

  Future<void> _startSessionAsync({
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
  }) async {
    unawaited(
      runSessionAndGetResult(
        userId: userId,
        sessionId: sessionId,
        questionId: questionId,
        trigger: trigger,
      ),
    );
  }

  /// Runs a full 5-second capture and returns the aggregated result once the
  /// camera closes. Stops any in-flight capture first so the latest trigger
  /// (e.g. result-shown right after question-shown) always wins.
  Future<EmotionSessionResult> runSessionAndGetResult({
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
  }) async {
    await stopCurrentSession();
    return captureAndSendResult(
      userId: userId,
      sessionId: sessionId,
      questionId: questionId,
      trigger: trigger,
    );
  }

  Future<void> _ensureInitialized() async {
    // Fast mode + no landmarks/classification: we only use the bounding box,
    // so this maximizes frames-per-second (more emotion samples in 5s).
    _faceDetector ??= FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableLandmarks: false,
        enableClassification: false,
        minFaceSize: 0.1,
      ),
    );

    if (_interpreter == null && !_modelLoaded) {
      try {
        // Multi-threaded inference so the (heavy float32 ViT) runs faster and
        // more frames complete within the 5s window.
        final options = InterpreterOptions()..threads = 4;
        _interpreter = await Interpreter.fromAsset(
          _modelAssetPath,
          options: options,
        );
        // Run the heavy ViT on a background isolate so batch inference after a
        // capture doesn't freeze the UI.
        _isolateInterpreter = await IsolateInterpreter.create(
          address: _interpreter!.address,
        );
        _modelLoaded = true;
        _log('TFLite model loaded from $_modelAssetPath');
      } catch (e) {
        _log(
          'Warning: Could not load TFLite model ($_modelAssetPath). Using fallback neutral emotion.',
        );
        _modelLoaded = false;
        _interpreter = null;
        _isolateInterpreter = null;
      }
    }

    if (_labels.isEmpty) {
      try {
        final labelsRaw = await _readAssetAsString(_labelsAssetPath);
        _labels = labelsRaw
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList(growable: false);
        _log('Loaded ${_labels.length} emotion labels.');
      } catch (e) {
        _log('Warning: Could not load labels ($_labelsAssetPath).');
        _labels = [];
      }
    }
  }

  Future<String> _readAssetAsString(String path) async {
    final data = await rootBundle.loadString(path);
    return data;
  }

  Future<EmotionSessionResult> captureAndSendResult({
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
    Duration duration = const Duration(seconds: _sessionDurationSeconds),
  }) async {
    final int myGeneration = ++_sessionGeneration;
    _lastResult = null; // Reset last result for new session
    _sessionRunning = true;
    _processingFrame = false;
    _isStopping = false;

    final counts = <String, int>{'happy': 0, 'neutral': 0, 'frustrated': 0};
    int framesWithFace = 0;
    int totalFramesProcessed = 0;

    try {
      // Request the permission if it has not been granted yet, instead of only
      // checking status. This self-heals the case where the OS dialog was never
      // actually shown (e.g. CAMERA missing from the manifest on a prior build).
      var permission = await Permission.camera.status;
      if (!permission.isGranted) {
        permission = await Permission.camera.request();
      }
      if (!permission.isGranted) {
        _log(
          'Camera permission not granted (status=$permission); '
          'sending noFaceDetected result.',
        );
        final result = EmotionSessionResult(
          vector: const {'happy': 0.0, 'neutral': 0.0, 'frustrated': 0.0},
          dominantEmotion: 'neutral',
          framesWithFace: 0,
          totalFramesProcessed: 0,
          noFaceDetected: true,
          durationSeconds: duration.inSeconds,
        );
        _lastResult = result;
        await _postEmotionResult(
          result,
          userId: userId,
          sessionId: sessionId,
          questionId: questionId,
          trigger: trigger,
        );
        return result;
      }

      await _ensureInitialized();

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _log('No camera available on device.');
        final result = EmotionSessionResult(
          vector: const {'happy': 0.0, 'neutral': 0.0, 'frustrated': 0.0},
          dominantEmotion: 'neutral',
          framesWithFace: 0,
          totalFramesProcessed: 0,
          noFaceDetected: true,
          durationSeconds: duration.inSeconds,
        );
        _lastResult = result;
        await _postEmotionResult(
          result,
          userId: userId,
          sessionId: sessionId,
          questionId: questionId,
          trigger: trigger,
        );
        return result;
      }

      final selectedCamera = _pickCamera(cameras);
      _cameraController = CameraController(
        selectedCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );

      await _cameraController!.initialize();
      if (!_sessionRunning) return _emptyResult(duration.inSeconds);

      _log('Camera initialized for silent capture.');

      _completer = Completer<void>();
      final endAt = DateTime.now().add(duration);

      // During the 5s window we only do the CHEAP work (face detect + crop
      // extraction) and stash the crops. Inference runs afterwards so no frame
      // is dropped while the (slow) model is busy.
      final List<Float32List> crops = <Float32List>[];

      await _cameraController!.startImageStream((CameraImage image) async {
        if (!_sessionRunning || _isStopping) return;

        totalFramesProcessed += 1;

        if (DateTime.now().isAfter(endAt)) {
          if (_completer != null && !_completer!.isCompleted) {
            _completer!.complete();
          }
          return;
        }

        if (_processingFrame || crops.length >= _maxStoredCrops) return;

        _processingFrame = true;
        try {
          final faces = await _detectFaces(
            image,
            selectedCamera.sensorOrientation,
          );

          if (!_sessionRunning || _isStopping) return;

          if (faces.isEmpty) {
            return;
          }

          final Face? targetFace = _pickLargestFace(faces);
          if (targetFace == null) return;

          final faceBox = targetFace.boundingBox;
          if (faceBox.width < _minimumFaceSizePx ||
              faceBox.height < _minimumFaceSizePx) {
            return;
          }

          final tensor = _extractNormalizedFaceTensor(image, faceBox);
          if (tensor != null) crops.add(tensor);
        } catch (e) {
          _log('Frame capture error: $e');
        } finally {
          _processingFrame = false;
        }
      });

      await _completer!.future;

      // Camera done: close it, then classify all collected crops at leisure.
      await stopCurrentSession();
      final selected = _subsampleCrops(crops, _maxInferenceCrops);
      _log(
        'CAPTURE done: ${crops.length} face crops collected, '
        'classifying ${selected.length} (post-capture)...',
      );
      for (final tensor in selected) {
        final emotion = await _classifyTensor(tensor);
        if (emotion == null) continue;
        counts[emotion] = (counts[emotion] ?? 0) + 1;
        framesWithFace += 1;
      }

      final result = _buildResult(
        counts: counts,
        framesWithFace: framesWithFace,
        totalFramesProcessed: totalFramesProcessed,
        durationSeconds: duration.inSeconds,
      );
      _lastResult = result;

      await _postEmotionResult(
        result,
        userId: userId,
        sessionId: sessionId,
        questionId: questionId,
        trigger: trigger,
      );
      return result;
    } catch (e) {
      _log('Emotion capture failed: $e');
      final result = _emptyResult(
        duration.inSeconds,
        total: totalFramesProcessed,
      );
      _lastResult = result;
      await _postEmotionResult(
        result,
        userId: userId,
        sessionId: sessionId,
        questionId: questionId,
        trigger: trigger,
      );
      return result;
    } finally {
      // Only clean up if a newer capture hasn't taken over in the meantime,
      // otherwise this stale capture would tear down the active camera session.
      if (myGeneration == _sessionGeneration) {
        await stopCurrentSession();
      }
    }
  }

  EmotionSessionResult _emptyResult(int durationSeconds, {int total = 0}) {
    return EmotionSessionResult(
      vector: const {'happy': 0.0, 'neutral': 0.0, 'frustrated': 0.0},
      dominantEmotion: 'neutral',
      framesWithFace: 0,
      totalFramesProcessed: total,
      noFaceDetected: true,
      durationSeconds: durationSeconds,
    );
  }

  Future<EmotionSessionResult?> stopAndGetResult() async {
    if (!_sessionRunning) return _lastResult;

    await stopCurrentSession();
    return _lastResult;
  }

  Future<void> stopCurrentSession() async {
    if (_isStopping) return;
    _isStopping = true;
    _sessionRunning = false;

    // Trigger completion if waiting
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete();
    }

    try {
      if (_cameraController != null &&
          _cameraController!.value.isStreamingImages) {
        await _cameraController!.stopImageStream();
        // Delay to ensure the native buffer is released
        await Future.delayed(const Duration(milliseconds: 250));
      }
    } catch (_) {}

    try {
      if (_cameraController != null) {
        await _cameraController!.dispose();
        // Extra breath after dispose
        await Future.delayed(const Duration(milliseconds: 100));
      }
    } catch (_) {}

    _cameraController = null;
    _completer = null;
    _isStopping = false;
  }

  CameraDescription _pickCamera(List<CameraDescription> cameras) {
    for (final camera in cameras) {
      if (camera.lensDirection == CameraLensDirection.front) {
        return camera;
      }
    }
    return cameras.first;
  }

  Future<List<Face>> _detectFaces(
    CameraImage image,
    int sensorOrientation,
  ) async {
    if (!_sessionRunning || _isStopping || _faceDetector == null) {
      return const [];
    }
    try {
      final inputImage = _toInputImage(image, sensorOrientation);
      if (inputImage == null) {
        return const [];
      }
      return await _faceDetector!.processImage(inputImage);
    } catch (e) {
      _log('DEBUG_FACE: processImage error: $e');
      return const [];
    }
  }

  InputImage? _toInputImage(CameraImage image, int sensorOrientation) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return null;
    }

    if (Platform.isAndroid) {
      final nv21Bytes = _convertYUV420ToNV21(image);
      return InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: _rotationFromDegrees(sensorOrientation),
          format: InputImageFormat.nv21,
          bytesPerRow: image.width,
        ),
      );
    }

    // iOS (BGRA8888)
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) {
      return null;
    }

    if (image.planes.isEmpty) {
      return null;
    }

    final WriteBuffer allBytes = WriteBuffer();
    for (final plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    final metadata = InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: _rotationFromDegrees(sensorOrientation),
      format: format,
      bytesPerRow: image.planes.first.bytesPerRow,
    );

    return InputImage.fromBytes(bytes: bytes, metadata: metadata);
  }

  Uint8List _convertYUV420ToNV21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final yBuffer = yPlane.bytes;
    final uBuffer = uPlane.bytes;
    final vBuffer = vPlane.bytes;

    final numPixels = width * height;
    final nv21 = Uint8List(numPixels + (numPixels ~/ 2));

    // Y plane
    int pos = 0;
    if (yPlane.bytesPerRow == width) {
      nv21.setRange(0, numPixels, yBuffer);
      pos = numPixels;
    } else {
      for (int row = 0; row < height; row++) {
        nv21.setRange(pos, pos + width, yBuffer, row * yPlane.bytesPerRow);
        pos += width;
      }
    }

    // UV plane (NV21: V, U, V, U...)
    final uvWidth = width ~/ 2;
    final uvHeight = height ~/ 2;

    for (int row = 0; row < uvHeight; row++) {
      for (int col = 0; col < uvWidth; col++) {
        final uIndex = row * uPlane.bytesPerRow + col * uPlane.bytesPerPixel!;
        final vIndex = row * vPlane.bytesPerRow + col * vPlane.bytesPerPixel!;

        nv21[pos++] = vBuffer[vIndex];
        nv21[pos++] = uBuffer[uIndex];
      }
    }

    return nv21;
  }

  InputImageRotation _rotationFromDegrees(int degrees) {
    switch (degrees) {
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      case 0:
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  Face? _pickLargestFace(List<Face> faces) {
    if (faces.isEmpty) {
      return null;
    }
    Face best = faces.first;
    double bestArea = best.boundingBox.width * best.boundingBox.height;
    for (final face in faces.skip(1)) {
      final area = face.boundingBox.width * face.boundingBox.height;
      if (area > bestArea) {
        best = face;
        bestArea = area;
      }
    }
    return best;
  }

  // Evenly pick at most [max] crops spread across the captured window so the
  // sample represents the whole 5s, not just the first frames.
  List<Float32List> _subsampleCrops(List<Float32List> crops, int max) {
    if (crops.length <= max) return crops;
    final step = crops.length / max;
    return List<Float32List>.generate(
      max,
      (i) => crops[(i * step).floor().clamp(0, crops.length - 1)],
    );
  }

  List<double> _softmax(List<double> logits) {
    if (logits.isEmpty) return logits;
    double maxLogit = logits.first;
    for (final v in logits) {
      if (v > maxLogit) maxLogit = v;
    }
    final exps = logits.map((e) => exp(e - maxLogit)).toList();
    double sum = 0;
    for (final v in exps) {
      sum += v;
    }
    if (sum == 0) return logits;
    return exps.map((e) => e / sum).toList(growable: false);
  }

  // Runs the model on an already-extracted, normalized face crop. Kept separate
  // from frame capture so crops can be collected cheaply during the 5s window
  // and classified afterwards (batch inference) without dropping frames.
  Future<String?> _classifyTensor(Float32List tensorValues) async {
    if (_interpreter == null || !_modelLoaded || _isolateInterpreter == null) {
      _log('INFER: model NOT loaded -> fallback neutral');
      return 'neutral';
    }

    final inputTensor = _interpreter!.getInputTensor(0);
    final outputTensor = _interpreter!.getOutputTensor(0);

    final outputLength = outputTensor.shape.reduce(
      (value, element) => value * element,
    );

    List<double> outputScores;

    if (inputTensor.type == TensorType.float32) {
      final input = List.generate(
        1,
        (_) => List.generate(
          _modelInputSize,
          (y) => List.generate(
            _modelInputSize,
            (x) => List.generate(
              3,
              (c) => tensorValues[(y * _modelInputSize + x) * 3 + c],
            ),
          ),
        ),
      );

      final output = List.generate(1, (_) => List.filled(outputLength, 0.0));
      await _isolateInterpreter!.run(input, output);
      outputScores = output.first
          .map((e) => (e as num).toDouble())
          .toList(growable: false);
    } else {
      final quant = inputTensor.params;
      final inputScale = quant.scale == 0 ? 1.0 : quant.scale;
      final inputZero = quant.zeroPoint;

      final int8Values = Int8List(tensorValues.length);
      for (int i = 0; i < tensorValues.length; i++) {
        final quantized = (tensorValues[i] / inputScale + inputZero)
            .round()
            .clamp(-128, 127);
        int8Values[i] = quantized;
      }

      final input = _reshapeInt8To4D(
        int8Values,
        1,
        _modelInputSize,
        _modelInputSize,
        3,
      );
      final output = _reshapeInt8To2D(Int8List(outputLength), 1, outputLength);
      await _isolateInterpreter!.run(input, output);

      final outQuant = outputTensor.params;
      final outScale = outQuant.scale == 0 ? 1.0 : outQuant.scale;
      final outZero = outQuant.zeroPoint;
      outputScores = output.first
          .map((e) => (e - outZero) * outScale)
          .map((e) => e.toDouble())
          .toList(growable: false);
    }

    // Model outputs raw logits -> convert to probabilities before thresholding.
    final probs = _softmax(outputScores);
    final top = _topPrediction(probs);

    final rawLabel = _labels.isNotEmpty && top.$1 < _labels.length
        ? _labels[top.$1]
        : 'neutral';
    _log(
      'INFER: label=$rawLabel conf=${top.$2.toStringAsFixed(2)} '
      '-> bucket=${_mapEmotion(rawLabel)} '
      'probs=[${probs.map((p) => p.toStringAsFixed(2)).join(",")}]',
    );

    // Skip (don't count) low-confidence frames so they don't bias to neutral.
    if (top.$2 < _confidenceThreshold) {
      return null;
    }

    return _mapEmotion(rawLabel);
  }

  Float32List? _extractNormalizedFaceTensor(CameraImage image, Rect faceBox) {
    final left = max(0, faceBox.left.floor());
    final top = max(0, faceBox.top.floor());
    final right = min(image.width - 1, faceBox.right.floor());
    final bottom = min(image.height - 1, faceBox.bottom.floor());

    if (right <= left || bottom <= top) {
      return null;
    }

    final width = right - left;
    final height = bottom - top;
    final values = Float32List(_modelInputSize * _modelInputSize * 3);

    for (int y = 0; y < _modelInputSize; y++) {
      final srcY = top + ((y / (_modelInputSize - 1)) * height).round();
      for (int x = 0; x < _modelInputSize; x++) {
        final srcX = left + ((x / (_modelInputSize - 1)) * width).round();

        final rgb = _readRgbPixel(image, srcX, srcY);
        final base = (y * _modelInputSize + x) * 3;
        // ViT (trpakov/vit-face-expression) expects pixels normalized to
        // [-1, 1] with mean=0.5, std=0.5 -> (pixel/255 - 0.5) / 0.5.
        values[base] = (rgb.$1 / 255.0 - 0.5) / 0.5;
        values[base + 1] = (rgb.$2 / 255.0 - 0.5) / 0.5;
        values[base + 2] = (rgb.$3 / 255.0 - 0.5) / 0.5;
      }
    }

    return values;
  }

  (int, int, int) _readRgbPixel(CameraImage image, int x, int y) {
    if (image.format.group == ImageFormatGroup.bgra8888) {
      final plane = image.planes.first;
      final index = y * plane.bytesPerRow + x * 4;
      final b = plane.bytes[index];
      final g = plane.bytes[index + 1];
      final r = plane.bytes[index + 2];
      return (r, g, b);
    }

    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final yIndex = y * yPlane.bytesPerRow + x;
    final uvRow = y ~/ 2;
    final uvCol = x ~/ 2;

    final uvPixelStride = uPlane.bytesPerPixel ?? 1;
    final uIndex = uvRow * uPlane.bytesPerRow + uvCol * uvPixelStride;
    final vIndex = uvRow * vPlane.bytesPerRow + uvCol * uvPixelStride;

    final yValue = yPlane.bytes[yIndex].toDouble();
    final uValue = uPlane.bytes[uIndex].toDouble();
    final vValue = vPlane.bytes[vIndex].toDouble();

    final r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
    final g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128))
        .round()
        .clamp(0, 255);
    final b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

    return (r, g, b);
  }

  (int, double) _topPrediction(List<double> scores) {
    if (scores.isEmpty) {
      return (0, 0.0);
    }
    int bestIndex = 0;
    double bestScore = scores[0];
    for (int i = 1; i < scores.length; i++) {
      if (scores[i] > bestScore) {
        bestScore = scores[i];
        bestIndex = i;
      }
    }
    return (bestIndex, bestScore);
  }

  String _mapEmotion(String label) {
    final normalized = label.toLowerCase().trim();
    if (normalized == 'happy' || normalized == 'happiness') {
      return 'happy';
    }
    if (normalized == 'neutral' ||
        normalized == 'sad' ||
        normalized == 'sadness') {
      return 'neutral';
    }
    return 'frustrated';
  }

  List<List<int>> _reshapeInt8To2D(Int8List values, int d1, int d2) {
    if (d1 != 1 || d2 != values.length) {
      throw ArgumentError('Unexpected 2D shape for int8 output tensor.');
    }
    return [values.toList(growable: false)];
  }

  List<List<List<List<int>>>> _reshapeInt8To4D(
    Int8List values,
    int d1,
    int d2,
    int d3,
    int d4,
  ) {
    if (d1 != 1 || d2 * d3 * d4 != values.length) {
      throw ArgumentError('Unexpected 4D shape for int8 input tensor.');
    }

    int cursor = 0;
    final frame = List.generate(
      d2,
      (_) =>
          List.generate(d3, (_) => List.generate(d4, (_) => values[cursor++])),
    );
    return [frame];
  }

  EmotionSessionResult _buildResult({
    required Map<String, int> counts,
    required int framesWithFace,
    required int totalFramesProcessed,
    required int durationSeconds,
  }) {
    if (framesWithFace == 0) {
      return EmotionSessionResult(
        vector: const {'happy': 0.0, 'neutral': 0.0, 'frustrated': 0.0},
        dominantEmotion: 'neutral',
        framesWithFace: 0,
        totalFramesProcessed: totalFramesProcessed,
        noFaceDetected: true,
        durationSeconds: durationSeconds,
      );
    }

    final vector = <String, double>{
      'happy': counts['happy']! / framesWithFace,
      'neutral': counts['neutral']! / framesWithFace,
      'frustrated': counts['frustrated']! / framesWithFace,
    };

    // Bias against neutral: if there's any meaningful engaged (happy) or
    // frustrated signal, let it win even if neutral has more frames. Neutral
    // only wins when both active emotions are below this small share.
    const activeOverride = 0.15;
    final happyShare = vector['happy']!;
    final frustratedShare = vector['frustrated']!;
    final String dominant;
    if (happyShare >= activeOverride || frustratedShare >= activeOverride) {
      dominant = happyShare >= frustratedShare ? 'happy' : 'frustrated';
    } else {
      dominant = vector.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }

    return EmotionSessionResult(
      vector: {
        'happy': double.parse(vector['happy']!.toStringAsFixed(4)),
        'neutral': double.parse(vector['neutral']!.toStringAsFixed(4)),
        'frustrated': double.parse(vector['frustrated']!.toStringAsFixed(4)),
      },
      dominantEmotion: dominant,
      framesWithFace: framesWithFace,
      totalFramesProcessed: totalFramesProcessed,
      noFaceDetected: false,
      durationSeconds: durationSeconds,
    );
  }

  Future<void> _postEmotionResult(
    EmotionSessionResult result, {
    required String userId,
    required String sessionId,
    required String questionId,
    required String trigger,
  }) async {
    // Final 5-second capture summary printed to the terminal.
    _log('──────────────────────────────────────────────');
    _log('FER RESULT | trigger=$trigger | question=$questionId');
    _log('  dominant   : ${result.dominantEmotion}');
    _log(
      '  vector     : happy=${result.vector['happy']} '
      'neutral=${result.vector['neutral']} '
      'frustrated=${result.vector['frustrated']}',
    );
    _log(
      '  faces      : ${result.framesWithFace}/${result.totalFramesProcessed} frames '
      '| noFace=${result.noFaceDetected} | ${result.durationSeconds}s',
    );
    _log('──────────────────────────────────────────────');

    try {
      final uri = Uri.parse('${BackendConfig.baseUrl}/emotion/result');
      final captureId =
          '${userId}_${sessionId}_${questionId}_${trigger}_${DateTime.now().millisecondsSinceEpoch}';
      final payload = result.toPayload(
        userId: userId,
        sessionId: sessionId,
        questionId: questionId,
        trigger: trigger,
        captureId: captureId,
      );
      final response = await http.post(
        uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        _log(
          'POST /emotion/result failed (${response.statusCode}): ${response.body}',
        );
        return;
      }

      _log(
        'POST /emotion/result success | session=$sessionId | question=$questionId | trigger=$trigger',
      );
    } catch (e) {
      _log('Failed posting /emotion/result: $e');
    }
  }

  void _log(String message) {
    _logController.add(message);
  }
}
