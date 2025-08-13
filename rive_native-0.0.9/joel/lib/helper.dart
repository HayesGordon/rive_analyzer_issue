import 'package:flutter/widgets.dart';

double get devicePixelRatio =>
    WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
