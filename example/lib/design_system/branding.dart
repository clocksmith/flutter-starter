import 'package:flutter/material.dart';
import 'package:ui/ui.dart';

ThemeData _theme(Brightness brightness) => createUiTheme(
  seedColor: const Color(0xff315b54),
  brightness: brightness,
  fontFamily: 'Manrope',
);

final _light = _theme(Brightness.light);
final _dark = _theme(Brightness.dark);

/// Built once per brightness. A rebuilt theme never equals the previous one
/// (its state-resolved styles are closures), and MaterialApp animates to any
/// unequal theme, rebuilding everything below it for the whole animation.
ThemeData appTheme({bool dark = false}) => dark ? _dark : _light;
