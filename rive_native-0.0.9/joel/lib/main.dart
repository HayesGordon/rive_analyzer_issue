import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:joel/scene.dart' as joel;
import 'package:rive_native/rive_native.dart' as rive;

void main() async {
  await rive.RiveNative.init();
  runApp(const JoelApp());
}

class JoelApp extends StatelessWidget {
  const JoelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      showPerformanceOverlay: true,
      home: JoelGame(),
    );
  }
}

class JoelGame extends StatefulWidget {
  const JoelGame({super.key});

  @override
  State<JoelGame> createState() => _JoelGameState();
}

class _JoelGameState extends State<JoelGame> {
  final rive.RenderTexture _renderTexture =
      rive.RiveNative.instance.makeRenderTexture();
  final JoelPainter _joelPainter = JoelPainter();

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _joelPainter.onPointerDown,
      onPointerMove: _joelPainter.onPointerMove,
      onPointerUp: _joelPainter.onPointerUp,
      child: _renderTexture.widget(painter: _joelPainter),
    );
  }

  @override
  void dispose() {
    _joelPainter.dispose();
    _renderTexture.dispose();
    super.dispose();
  }
}

enum JoelGameState {
  mainMenu,
  scene,
}

enum JoelFade { fadeIn, fadeOut, complete }

final class JoelPainter extends rive.RenderTexturePainter {
  double _darken = 1.0;

  JoelGameState _state = JoelGameState.mainMenu;
  JoelFade _fadeState = JoelFade.complete;
  joel.Scene? _gameScene;
  late IntroScene _introScene;
  JoelPainter() {
    _introScene = IntroScene()
      ..load().then((_) {
        _fadeState = JoelFade.fadeIn;
      });
  }

  @override
  void dispose() {
    _gameScene?.dispose();
    _introScene.dispose();
    super.dispose();
  }

  Size _fadeSize = Size.zero;
  rive.RenderPath? _path;
  final rive.RenderPaint _paint = rive.Factory.rive.makePaint()
    ..color = const Color(0xFF000000)
    ..style = rive.PaintingStyle.fill;

  bool _requestedStart = false;

  static const double fadeSpeed = 0.8;
  @override
  bool paint(rive.RenderTexture texture, double devicePixelRatio, Size size,
      double elapsedSeconds) {
    switch (_fadeState) {
      case JoelFade.fadeIn:
        _darken -= elapsedSeconds * fadeSpeed;
        if (_darken <= 0) {
          _darken = 0;
          _fadeState = JoelFade.complete;
          if (_state == JoelGameState.scene) {
            _gameScene?.start();
          }
        }
        break;
      case JoelFade.fadeOut:
        _darken += elapsedSeconds * fadeSpeed;
        if (_darken >= 1) {
          _darken = 1;
          _fadeState = JoelFade.complete;
          if (_state == JoelGameState.scene) {
            // Fade in to main menu...
            _gameScene?.dispose();
            _gameScene = null;

            _introScene.load().then((_) {
              _state = JoelGameState.mainMenu;
              _fadeState = JoelFade.fadeIn;
            });
          } else if (_state == JoelGameState.mainMenu) {
            // Fade in to scene once it loads
            joel.Scene.load().then((scene) {
              _introScene.dispose();
              _gameScene = scene;

              _state = JoelGameState.scene;
              _fadeState = JoelFade.fadeIn;
            });
          }
        }
        break;
      case JoelFade.complete:
        if (_state == JoelGameState.scene) {
          if (_gameScene?.isOver == true) {
            _fadeState = JoelFade.fadeOut;
          }
        } else if (_requestedStart) {
          _fadeState = JoelFade.fadeOut;
          _requestedStart = false;
        }
        break;
    }
    var renderer = texture.renderer;

    switch (_state) {
      case JoelGameState.scene:
        _gameScene?.draw(renderer, elapsedSeconds, size);
        break;
      case JoelGameState.mainMenu:
        _introScene.advance(elapsedSeconds);
        final intro = _introScene.intro;
        if (intro != null) {
          renderer.save();
          renderer.align(
              rive.Fit.cover,
              Alignment.center,
              rive.AABB.fromMinMax(
                  rive.Vec2D(), rive.Vec2D.fromValues(size.width, size.height)),
              intro.bounds, 
              1, /*paintPixelRatio*/);
          intro.draw(renderer);
          renderer.restore();

          final introButton = _introScene.introButton;
          if (introButton != null) {
            renderer.save();
            renderer.align(
                rive.Fit.none,
                const Alignment(0.0, 0.75),
                rive.AABB.fromMinMax(rive.Vec2D(),
                    rive.Vec2D.fromValues(size.width, size.height)),
                introButton.bounds, 
              1, /*paintPixelRatio*/);
            introButton.draw(renderer);
            renderer.restore();
          }
        }
        break;
    }

    if (_darken != 0) {
      if (_fadeSize != size) {
        _path = rive.Factory.rive.makePath(true);
        _path!.moveTo(0, 0);
        _path!.lineTo(size.width, 0);
        _path!.lineTo(size.width, size.height);
        _path!.lineTo(0, size.height);
        _path!.close();

        _fadeSize = size;
      }
      renderer.drawPath(
        _path!,
        _paint..color = _paint.color.withOpacity(_darken),
      );
    }
    return true;
  }

  void onPointerDown(PointerDownEvent event) {
    if (_fadeState == JoelFade.complete &&
        _state == JoelGameState.mainMenu &&
        !_requestedStart) {
      _introScene.pressStart();
      _requestedStart = true;

      return;
    }
    _gameScene?.onPointerDown(event);
  }

  void onPointerMove(PointerMoveEvent event) =>
      _gameScene?.onPointerMove(event);

  void onPointerUp(PointerUpEvent event) => _gameScene?.onPointerUp(event);

  @override
  Color get background => const Color(0xFFD5B2BE);
}

class IntroScene {
  rive.File? _introFile;
  rive.Artboard? _intro;
  rive.Artboard? _introButton;
  rive.StateMachine? _introButtonMachine;
  rive.StateMachine? _introMachine;

  rive.Artboard? get intro => _intro;
  rive.Artboard? get introButton => _introButton;

  Future<void> load() {
    return rootBundle.load('assets/intro.riv').then((data) {
      var bytes = data.buffer.asUint8List();
      rive.File.decode(bytes, riveFactory:rive.Factory.rive).then((file) {
        _introFile = file;
        if (_introFile == null) {
          return null;
        } else {
          _intro = _introFile!.artboard('Screen');
          if (_intro != null) {
            _introMachine = _intro!.defaultStateMachine();
          }
          _introButton = _introFile!.artboard('button');
          if (_introButton != null) {
            _introButtonMachine = _introButton!.defaultStateMachine();
          }
        }
      });
    });
  }

  void advance(double elapsedSeconds) {
    _introMachine?.advance(elapsedSeconds,true);
    _introButtonMachine?.advance(elapsedSeconds,true);
  }

  void pressStart() {
    _introButtonMachine?.trigger('Pressed')?.fire();
  }

  void dispose() {
    _introButtonMachine?.dispose();
    _introButtonMachine = null;
    _introMachine?.dispose();
    _introMachine = null;
    _intro?.dispose();
    _intro = null;
    _introButton?.dispose();
    _introButton = null;

    _introFile?.dispose();
    _introFile = null;
  }
}
