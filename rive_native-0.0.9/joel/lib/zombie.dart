import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:joel/dynamic_scene_object.dart';
import 'package:joel/scene.dart';
import 'package:rive_native/rive_native.dart' as rive;

var _rand = Random();

/// This is cached version of a zombie artboard and its state machine. This is
/// used to avoid having to load the same artboard multiple times, and to avoid
/// advancing "similar" state machines for multiple zombies.
///
/// The cached version of the artboard + state machine is swapped out when a
/// zombie is hit, as at that point a unique state machine is needed to
/// animate the zombie's damage and death animations.
class CachedZombie {
  final rive.Artboard artboard;
  final rive.StateMachine stateMachine;

  late final double _poseValue;
  double get poseValue => _poseValue;

  late final bool _isRunning;
  bool get isRunning => _isRunning;

  CachedZombie(this.artboard, this.stateMachine) {
    _poseValue = _rand.nextInt(5).toDouble();
    _isRunning = _poseValue == 4;
  }

  void dispose() {
    stateMachine.dispose();
    artboard.dispose();
  }
}

class ZombieCache {
  final List<rive.StateMachine> _machines = [];
  final List<CachedZombie> _zombies = [];
  List<rive.StateMachine> get stateMachines => _machines;

  ZombieCache._();

  factory ZombieCache.make(rive.File file) {
    final cache = ZombieCache._();
    cache._setupArtboardCache(file);
    return cache;
  }

  void _setupArtboardCache(rive.File file) {
    const skinCount = 8;
    for (var i = 1; i <= skinCount; i++) {
      var artboard = file.artboard('Male Zombie $i');
      var machine = artboard!.defaultStateMachine();
      artboard.frameOrigin = false;
      _zombies.add(CachedZombie(artboard, machine!));
    }

    for (var i = 1; i <= skinCount; i++) {
      var artboard = file.artboard('Female Zombie $i');
      var machine = artboard!.defaultStateMachine();
      artboard.frameOrigin = false;
      _zombies.add(CachedZombie(artboard, machine!));
    }

    for (var element in _zombies) {
      _machines.add(element.stateMachine);
    }
  }

  static String arboardNameFromZombieId(int zombieId) {
    if (zombieId <= 8) {
      return 'Male Zombie $zombieId';
    } else {
      return 'Female Zombie ${zombieId - 8}';
    }
  }

  void dispose() {
    for (var element in _zombies) {
      element.dispose();
    }
  }
}

/// A specialization of DynamicSceneObject with logic specific to Zombie
/// StaetMachine input handling for walking, multiple skin switching, taking
/// damage, etc.
class ZombieSceneObject extends DynamicSceneObject {
  rive.NumberInput pose;
  late rive.NumberInput hit;
  late rive.BooleanInput deadMachineGun;
  late rive.BooleanInput deadRailGun;
  rive.TriggerInput? _hitLeft;
  rive.TriggerInput? _hitRight;
  late final List<rive.TriggerInput> bulletHits;
  int _bulletHit = 0;
  double phase = 0;
  double originalX;
  static final Random _rand = Random();

  bool _isCached = true;
  bool get isCached => _isCached;

  final int zombieId;
  final CachedZombie cachedZombie;

  late double _numDeath;
  double _advancedTime = 0;

  static ZombieSceneObject? makeFromCache({
    required Scene scene,
    required rive.File file,
    required double y,
    required Size range,
    required double pad,
    required ZombieCache cache,
  }) {
    final randomZombieId = _rand.nextInt(cache._zombies.length) + 1;
    final artboard = cache._zombies[randomZombieId - 1].artboard;

    // Try [retry] times to find a spot for this zombie to spawn. Trying to find
    // a spot that doesn't overlap with any other characters.
    var retry = 40;
    for (int r = 0; r < retry; r++) {
      bool valid = true;
      var offset = rive.Vec2D.fromValues(pad + _rand.nextDouble() * range.width,
          y + _rand.nextDouble() * range.height);
      var aabb = artboard.bounds.offset(offset.x, offset.y);
      aabb = rive.AABB.pad(aabb, -180);

      scene.tree.query(aabb, (proxy, object) {
        switch (object.classification) {
          case SceneClassification.character:
            valid = false;
            return false;
          default:
            return true;
        }
      });
      if (valid || (r == retry - 1)) {
        var stateMachine = cache.stateMachines[randomZombieId - 1];

        return ZombieSceneObject(
          scene: scene,
          artboard: artboard,
          machine: stateMachine,
          offset: offset,
          zombieId: randomZombieId,
          cachedZombie: cache._zombies[randomZombieId - 1],
        );
      }
    }

    return null;
  }

  ZombieSceneObject({
    required super.scene,
    required super.artboard,
    required super.machine,
    required super.offset,
    required this.cachedZombie,
    required this.zombieId,
  })  : pose = machine.number('Pose')!,
        originalX = offset.x {
    pose.value = cachedZombie.poseValue;
    phase = _rand.nextDouble() * 2 * pi;
    _numDeath = _rand.nextInt(8).toDouble();
    machine.number('NumDeath')?.value = _numDeath;
    _advancedTime = _rand.nextDouble() * 12.3;
    machine.advance(_advancedTime, true);
  }
  bool _isDead = false;
  bool get isDead => _isDead;

  @override
  bool advance(double elapsedSeconds) {
    if (_isDead) {
      return true;
    }
    _advancedTime += elapsedSeconds;
    double speed = cachedZombie.isRunning ? 250 : 100;
    phase += elapsedSeconds;
    if (!scene.character.isDead &&
        (offset - scene.character.offset).squaredLength() < 600 * 600) {
      var d = scene.character.offset - offset;
      d.norm();
      d.y = -1;
      move(d * elapsedSeconds * speed);
      originalX = offset.x;
      phase = 0;
      // move(rive.Vec2D.fromValues((originalX + d * 2) - offset.x,
      //     elapsedSeconds * -100 * _rand.nextDouble()));
    } else if (scene.character.isDead &&
        (offset - scene.character.offset).squaredLength() < 600 * 600) {
      var d = offset - scene.character.offset;
      d.norm();
      d.y = -1;
      move(d * elapsedSeconds * speed);
      originalX = offset.x;
      phase = 0;
    } else {
      move(rive.Vec2D.fromValues(
          (originalX + sin(phase * 0.5) * 100) - offset.x,
          elapsedSeconds * -speed * _rand.nextDouble()));
    }
    return true;
  }

  @override
  void draw(rive.Renderer renderer) {
    renderer.save();
    renderer.translate(offset.x, offset.y);
    artboard.draw(renderer);
    renderer.restore();
  }

  @override
  void dispose() {
    // Dispose of non-cached zombies. Cached zombies are only disposed when the
    // scene is destroyed.
    _advancedTime = 0;
    if (!_isCached) {
      super.dispose();
    }
  }

  static const List<String> machineGunText = [
    'SPLAT!!',
    'SQUISH!',
    'SPROOCH!!',
    'BYEEE!!',
    'WHOMP!',
    'SCHLIP!!',
    'SCRUNCH!',
    'SPLUT!',
    'SPOOT!',
    'SMASH!!',
    'SLAM!',
    'SLASH!!',
  ];
  static const List<String> railGunText = [
    'ZAP!!',
    'FLOOMP!!',
    'VOOSH!!',
    'FLASH!',
    'FLUSH!!',
    'FLUMP!',
    'ZIP!',
    'ZOOM!',
    'ZLOPP!!',
    'VOOMP!',
    'FZZZZ!!',
    'WHOMP!!',
    'WTF?!',
    'FZZT!!'
  ];

  bool damage(bool isRailGun) {
    if (_isCached) {
      // If this is the first hit, swap artboard
      _swapCachedArtboard();
    }

    if (_bulletHit < bulletHits.length && _rand.nextBool()) {
      bulletHits[_bulletHit].fire();
      _bulletHit++;
      return _isDead;
    }
    if (_isDead) {
      return _isDead;
    }
    if (hit.value == 2) {
      scene.character.kills++;
      if (isRailGun) {
        artboard.setText('Zap',
            '${railGunText[_rand.nextInt(railGunText.length)]} x${scene.character.kills}');
        deadRailGun.value = true;
        // TODO: this is a hack, investigate alternative. If _isDead is set
        // immediately, then the railgun death animation doesn't play.
        WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
          _isDead = true;
        });
      } else {
        artboard.setText('Splat',
            '${machineGunText[_rand.nextInt(machineGunText.length)]} x${scene.character.kills}');
        deadMachineGun.value = _isDead = true;
      }
      return _isDead;
    }
    hit.value += 1;
    if (hit.value == 2 && _rand.nextDouble() > 0.8) {
      // Lose arm or part:
      var partOption = ['Arm', 'Leg', 'Leg bone'];
      var artboard =
          scene.zombie.artboard(partOption[_rand.nextInt(partOption.length)]);

      if (artboard != null) {
        artboard.frameOrigin = false;
        scene.add(
          ArmSceneObject(
            scene: scene,
            artboard: artboard,
            machine: artboard.defaultStateMachine()!,
            offset: offset,
          ),
        );
      }
    }
    return false;
  }

  void hitLeft() {
    if (_isCached) {
      _swapCachedArtboard();
    }
    _hitLeft?.fire();
  }

  void hitRight() {
    if (_isCached) {
      _swapCachedArtboard();
    }
    _hitRight?.fire();
  }

  /// Replaces the current cached artboard with a new one. The newly created
  /// artboard will match the cached version, and the current machine will be
  /// forwarded to the current time.
  void _swapCachedArtboard() {
    _isCached = false;

    artboard =
        scene.zombie.artboard(ZombieCache.arboardNameFromZombieId(zombieId))!;
    artboard.frameOrigin = false;
    machine = artboard.defaultStateMachine()!;
    pose = machine.number('Pose')!;
    hit = machine.number('Hit')!;
    deadMachineGun = machine.boolean('IsDeath')!;
    deadRailGun = machine.boolean('Death_2')!;
    bulletHits = [
      machine.trigger('Bullet_1')!,
      machine.trigger('Bullet_2')!,
      machine.trigger('Bullet_3')!,
    ];

    pose.value = cachedZombie.poseValue;
    machine.number('NumDeath')?.value = _numDeath;
    machine.advance(_advancedTime, true); // forward machine to current time
    _hitLeft = machine.trigger('hitLeft');
    _hitRight = machine.trigger('hitRight');
  }
}

class HeadSceneObject extends DynamicSceneObject {
  final rive.NumberInput rot2D;
  final rive.NumberInput rot3D;
  final double speedX, speedY;
  final rive.Vec2D velocity;
  HeadSceneObject({
    required super.scene,
    required super.artboard,
    required super.machine,
    required super.offset,
  })  : rot2D = machine.number('numRot2D')!,
        rot3D = machine.number('numRot3D')!,
        speedX = 10 + _rand.nextDouble() * 15,
        speedY = 10 + _rand.nextDouble() * 15,
        velocity = rive.Vec2D.fromValues(-600 + _rand.nextDouble() * 1200,
            -1300 - _rand.nextDouble() * 700) {
    machine.boolean('Direction')?.value = _rand.nextBool();
  }

  double scale = 1.0;

  @override
  bool advance(double elapsedSeconds) {
    if (scale > 10) {
      return false;
    }
    scale += elapsedSeconds * 4;
    rot2D.value += elapsedSeconds * speedX;
    rot3D.value += elapsedSeconds * speedY;
    offset += velocity * elapsedSeconds;
    var updatedBounds = artboard.bounds;
    updatedBounds[0] *= scale;
    updatedBounds[1] *= scale;
    updatedBounds[2] *= scale;
    updatedBounds[3] *= scale;
    bounds = updatedBounds.offset(offset.x, offset.y);
    scene.tree.placeProxy(
      sceneTreeProxy,
      aabb,
      padding: 100,
    );
    artboard.renderTransform = renderTransform;
    return true;
  }

  @override
  rive.Mat2D get renderTransform {
    var transform = rive.Mat2D.fromTranslate(offset.x, offset.y);
    transform[0] = scale;
    transform[3] = scale;
    return transform;
  }

  @override
  SceneClassification get classification => SceneClassification.sky;

  @override
  void draw(rive.Renderer renderer) {
    renderer.save();
    renderer.transform(renderTransform);
    artboard.draw(renderer);
    renderer.restore();
  }
}

class ArmSceneObject extends DynamicSceneObject {
  final rive.NumberInput rotation;
  final rive.TriggerInput done;
  final double speedX, speedY;
  double z = 0;
  double speedZ = 6;
  final rive.Vec2D velocity;
  rive.Vec2D logicalOffset;
  ArmSceneObject({
    required super.scene,
    required super.artboard,
    required super.machine,
    required rive.Vec2D offset,
  })  : rotation = machine.number('numAmount')!,
        done = machine.trigger('End')!,
        speedX = (_rand.nextBool() ? -1 : 1) * 20 + _rand.nextDouble() * 15,
        speedY = 10 + _rand.nextDouble() * 15,
        velocity = rive.Vec2D.fromValues(-600 + _rand.nextDouble() * 1200, 0),
        logicalOffset = offset,
        super(offset: rive.Vec2D.clone(offset)) {
    machine.boolean('IsDirection')?.value = _rand.nextBool();
    if (speedX < 0) {
      rotation.value = 100;
    }
  }

  double scale = 1.0;
  bool isDone = false;
  double doneTime = 0;

  @override
  SceneClassification get classification =>
      z > 1 ? SceneClassification.sky : SceneClassification.character;

  @override
  bool advance(double elapsedSeconds) {
    // if (scale > 10) {
    //   return false;
    // }
    // scale += elapsedSeconds * 4;

    if (isDone) {
      doneTime += elapsedSeconds;
      if (doneTime > 2) {
        return false;
      }
    } else {
      speedZ += -9.8 * elapsedSeconds;
      rotation.value += elapsedSeconds * speedX;
      z += speedZ * elapsedSeconds;
      logicalOffset += velocity * elapsedSeconds;
      offset.x = logicalOffset.x;
      offset.y = logicalOffset.y - z * 512.8;

      if (z <= 0) {
        z = 0;
        done.fire();
        isDone = true;
      }
    }

    scale = 1.0 + z * z;
    var updatedBounds = artboard.bounds;
    updatedBounds[0] *= scale;
    updatedBounds[1] *= scale;
    updatedBounds[2] *= scale;
    updatedBounds[3] *= scale;
    bounds = updatedBounds.offset(offset.x, offset.y);
    scene.tree.placeProxy(
      sceneTreeProxy,
      aabb,
      padding: 100,
    );
    artboard.renderTransform = renderTransform;
    return true;
  }

  @override
  rive.Mat2D get renderTransform {
    var transform = rive.Mat2D.fromTranslate(offset.x, offset.y);
    transform[0] = scale;
    transform[3] = scale;
    return transform;
  }

  @override
  void draw(rive.Renderer renderer) {
    renderer.save();
    renderer.transform(renderTransform);
    artboard.draw(renderer);
    renderer.restore();
  }
}
