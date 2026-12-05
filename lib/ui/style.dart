import 'package:flutter/painting.dart';

/// Monospaced text without ligatures, so != stays != (not a single symbol).
const monoStyle = TextStyle(
  fontFamily: 'JetBrainsMono',
  fontSize: 14,
  height: 1.35,
  fontFeatures: [FontFeature.disable('calt'), FontFeature.disable('liga')],
);
