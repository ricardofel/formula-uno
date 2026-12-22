import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

const carModelAsset = 'assets/models/car.glb';
const carImageAsset = 'assets/images/car_fallback.png';

/// Visor 3D con imagen fija de respaldo. El modelo es decorativo: si falta, no
/// carga o el teléfono no admite WebGL, se ve la imagen y se puede seguir jugando.
class CarViewer extends StatefulWidget {
  const CarViewer({super.key, this.modelAsset = carModelAsset});

  final String modelAsset;

  @override
  State<CarViewer> createState() => _CarViewerState();
}

enum _ViewerState { checking, loading, ready, failed }

class _CarViewerState extends State<CarViewer> {
  /// Hay teléfonos cuyo WebView no carga el modelo ni avisa del error.
  static const _loadLimit = Duration(seconds: 20);

  _ViewerState _state = _ViewerState.checking;
  Timer? _limit;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    try {
      await rootBundle.load(widget.modelAsset);
      _limit = Timer(_loadLimit, () {
        if (_state == _ViewerState.loading) _set(_ViewerState.failed);
      });
      _set(_ViewerState.loading);
    } on Object {
      _set(_ViewerState.failed);
    }
  }

  void _set(_ViewerState state) {
    if (mounted) setState(() => _state = state);
  }

  @override
  void dispose() {
    _limit?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showModel =
        _state == _ViewerState.loading || _state == _ViewerState.ready;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showModel)
          ModelViewer(
            src: widget.modelAsset,
            alt: 'Monoplaza en 3D',
            autoRotate: true,
            autoRotateDelay: 0,
            rotationPerSecond: '18deg',
            cameraControls: true,
            disablePan: true,
            disableZoom: true,
            interactionPrompt: InteractionPrompt.none,
            // Distancia fija: de lado, el coche mide 5,5 m y debe caber al girar.
            cameraOrbit: '35deg 76deg 9.6m',
            maxCameraOrbit: 'auto auto 9.6m',
            cameraTarget: '0m 0.38m 0m',
            fieldOfView: '30deg',
            environmentImage: 'neutral',
            exposure: 1.1,
            shadowIntensity: 1,
            shadowSoftness: 0.8,
            backgroundColor: Colors.transparent,
            relatedJs: '''
              const viewer = document.querySelector('model-viewer');
              viewer.addEventListener('load', () => CarStatus.postMessage('ready'));
              viewer.addEventListener('error', () => CarStatus.postMessage('failed'));
            ''',
            javascriptChannels: {
              JavascriptChannel(
                'CarStatus',
                onMessageReceived: (message) => _set(
                  message.message == 'ready'
                      ? _ViewerState.ready
                      : _ViewerState.failed,
                ),
              ),
            },
          ),
        if (_state != _ViewerState.ready)
          Image.asset(
            carImageAsset,
            fit: BoxFit.contain,
            semanticLabel: 'Monoplaza',
          ),
      ],
    );
  }
}
