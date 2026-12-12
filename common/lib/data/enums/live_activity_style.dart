/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

/// How the live activity looks. Mirrors `LiveActivityStyle` on iOS, the names are shared with it.
enum LiveActivityStyle {
  /// The picture of the print grows with the progress, a nozzle draws the toolpath
  toolpath,

  /// A spool unwinds its filament, the picture of the print is in the background
  spool,

  /// The design before the redesign: text and a progress bar
  classic;

  static LiveActivityStyle fromName(String? name) =>
      values.firstWhere((style) => style.name == name, orElse: () => toolpath);
}
