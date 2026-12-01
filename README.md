# panes

[![pub package](https://img.shields.io/pub/v/panes.svg)](https://pub.dev/packages/panes)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT)
[![Flutter](https://img.shields.io/badge/Flutter-%E2%89%A53.0-02569B?logo=flutter)](https://flutter.dev)

A powerful Flutter package for creating complex, resizable, multi-pane layouts. Ideal for building IDE-like interfaces, advanced dashboards, and desktop applications.

![Panes Example](https://raw.githubusercontent.com/SoFluffyOS/panes/develop/example/demo.gif)

## Features

- 🪟 **Flexible Layouts**: Create complex arrangements with resizable horizontal and vertical panes.
- 📱 **Responsive**: Works great on Desktop and Web, providing a native-feeling experience.
- 🎨 **Theming**: Fully customizable appearance using `PaneTheme` to match your app's design.
- ⌨️ **Programmatic Control**: Show, hide, maximize, and resize panes using `PaneController`.
- ➕ **Dynamic Management**: Add, remove, or update panes at runtime without losing state.
- 💾 **Save/Load State**: Serialize and restore layout configurations with `save()` and `load()`.
- 📑 **Tabbed Interfaces**: Built-in support for tabbed panes with icons and action buttons.
- 🖱️ **Customizable Resizers**: Control the thickness, color, and hit-test area of split handlers.
- ⌨️ **Keyboard Accessibility**: Resizers are focusable (Tab) and controllable with Arrow keys.
- 🔄 **Reset & Maximize**: Double-tap resizers to reset sizes, or maximize any pane to full area.

## Getting started

Add `panes` to your `pubspec.yaml`:

```yaml
dependencies:
  panes: ^1.6.0
```

Or run:

```bash
flutter pub add panes
```

## Usage

### Flexible Layouts with MultiPane

`MultiPane` gives you full control to build arbitrary split-view layouts (horizontal or vertical, nested, etc.). This is the core widget of the package.

1. **Define your panes:**

```dart
final controller = PaneController(
  entries: [
    PaneEntry(
      id: 'sidebar',
      initialSize: PaneSize.pixel(250),
      minSize: PaneSize.pixel(100),
      autoHide: true,
    ),
    PaneEntry(
      id: 'content',
      initialSize: PaneSize.fraction(1.0),
    ),
  ],
);
```

2. **Render the MultiPane:**

```dart
MultiPane(
  direction: Axis.horizontal,
  controller: controller,
  paneBuilder: (context, id, animationProgress) => switch (id) {
    'sidebar' => Sidebar(),
    'content' => Content(),
    _ => const SizedBox(),
  },
)
```

### Animating Pane Content

Every builder receives an `animationProgress` value from `0.0` to `1.0`. It tracks how far a pane has opened while it is shown or hidden:

- `1.0` when the pane is fully open, `0.0` when it is fully collapsed.
- Pixel-sized panes animate between the two on `show`, `hide`, and `toggle`.
- Fraction-sized panes and maximized panes always get `1.0`.
- With reduce motion on (`MediaQueryData.disableAnimations`), it jumps straight to the end value.

Use it to fade or slide the content along with the pane, or ignore it with `_`:

```dart
MultiPane(
  direction: Axis.horizontal,
  controller: controller,
  paneBuilder: (context, id, animationProgress) => Opacity(
    opacity: animationProgress.clamp(0.0, 1.0),
    child: switch (id) {
      'sidebar' => Sidebar(),
      _ => Content(),
    },
  ),
)
```

The pane keeps its full size while it animates and is clipped by the opening edge, so the content never reflows mid-animation. Tune the motion with `animationDuration` and `animationCurve` on `MultiPane`.

### Dynamic Pane Management

`PaneController` allows you to modify the layout at runtime:

```dart
// Add a new pane at the end
controller.addPane(
  PaneEntry(
    id: 'new-panel',
    initialSize: PaneSize.fraction(0.5),
  ),
);

// Add at a specific position
controller.addPane(entry, index: 1);

// Remove a pane and clean up its state
controller.removePane('new-panel');

// Update pane constraints (e.g., change minSize)
controller.updatePane(
  entry.copyWith(minSize: PaneSize.pixel(200)),
);
```

### Standard IDE Layout

For common IDE-like structures, `IdeLayout` provides a pre-configured setup with sidebars and a center area.

```dart
import 'package:flutter/material.dart';
import 'package:panes/panes.dart';

void main() {
  runApp(const MaterialApp(home: MyIde()));
}

class MyIde extends StatefulWidget {
  const MyIde({super.key});

  @override
  State<MyIde> createState() => _MyIdeState();
}

class _MyIdeState extends State<MyIde> {
  late final IdeController _controller;

  @override
  void initState() {
    super.initState();
    _controller = IdeController(
      leftSize: PaneSize.pixel(250),
      rightSize: PaneSize.pixel(250),
      bottomSize: PaneSize.pixel(150),
      // Right and bottom panels are hidden by default
      rightVisible: true,
      bottomVisible: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IdeLayout(
        controller: _controller,
        // Left Sidebar (e.g., File Explorer)
        leftPanelBuilder: (context, animationProgress) => Container(
          color: Colors.grey[200],
          child: const Center(child: Text('Explorer')),
        ),
        // Center Area (e.g., Code Editor)
        centerBuilder: (context, animationProgress) => Container(
          color: Colors.white,
          child: const Center(child: Text('Editor')),
        ),
        // Right Sidebar (e.g., Outline)
        rightPanelBuilder: (context, animationProgress) => Container(
          color: Colors.grey[200],
          child: const Center(child: Text('Outline')),
        ),
        // Bottom Panel (e.g., Terminal)
        bottomPanelBuilder: (context, animationProgress) => Container(
          color: Colors.black,
          child: const Center(
            child: Text('Terminal', style: TextStyle(color: Colors.white)),
          ),
        ),
      ),
    );
  }
}
```

Toggle panels from anywhere with `_controller.toggleLeft()`, `toggleRight()`, and `toggleBottom()`. Like `MultiPane`, each `IdeLayout` builder gets an `animationProgress` value (see [Animating Pane Content](#animating-pane-content)).

### Bottom Panel Layout

`IdeController.bottomLayout` controls where the bottom panel sits relative to the side panes. You can set it in the constructor or change it at runtime. Pane sizes, visibility, and widget state carry over when it changes.

```text
contained (default)        fullWidth
┌────┬────────┬─────┐      ┌────┬────────┬─────┐
│    │ editor │     │      │left│ editor │right│
│left├────────┤right│      ├────┴────────┴─────┤
│    │ bottom │     │      │      bottom       │
└────┴────────┴─────┘      └───────────────────┘

extendLeft                 extendRight
┌────┬────────┬─────┐      ┌────┬────────┬─────┐
│left│ editor │     │      │    │ editor │right│
├────┴────────┤right│      │left├────────┴─────┤
│   bottom    │     │      │    │    bottom    │
└─────────────┴─────┘      └────┴──────────────┘
```

```dart
final controller = IdeController(bottomLayout: IdeBottomLayout.fullWidth);

// Switch at runtime
controller.bottomLayout = IdeBottomLayout.extendLeft;
```

In `extendLeft` and `extendRight`, the extended side pane moves from `rootController` to `topController`. Use the layout-aware helpers rather than assuming which controller holds a pane:

```dart
controller.controllerOf(IdePane.left).resetSize(IdePane.left.id);

// Maximize a pane to fill the whole layout, in any bottom layout
controller.toggleMaximize(IdePane.bottom);
print(controller.maximizedPane); // IdePane.bottom
```

### Listening to Pane State Changes

`IdeLayout` provides callbacks to react to visibility and maximize state changes:

```dart
IdeLayout(
  controller: _controller,
  // Called when any pane's visibility changes
  onPaneStateChanged: (IdePane pane, bool isVisible) {
    print('$pane is now ${isVisible ? "visible" : "hidden"}');
  },
  // Called when maximize state changes (true = fully maximized)
  onMaximizeStateChanged: (bool isMaximized) {
    print('Maximized: $isMaximized');
  },
  // ... builders
)
```

The `IdePane` enum provides pane identifiers with embedded string IDs:

```dart
enum IdePane {
  left('left'),
  right('right'),
  bottom('bottom'),
  center('center'),
  centerContainer('centerContainer');

  final String id;

  const IdePane(this.id);
}
```

### Tabbed Panes

Use `TabbedPane` to easily create a panel with tabs, headers, and actions.

```dart
TabbedPane(
  selectedIndex: _selectedIndex,
  onTabSelected: (index) => setState(() => _selectedIndex = index),
  labels: const ['Terminal', 'Output', 'Debug'],
  icons: const [Icons.terminal, Icons.text_snippet, Icons.bug_report],
  actions: [
    IconButton(
      icon: const Icon(Icons.add, size: 16),
      onPressed: () {},
    ),
  ],
  tabBuilder: (context, index) {
    return Center(child: Text('Content for tab $index'));
  },
)
```

### Theming

`PaneThemeData` is a `ThemeExtension`, so you can apply it via `ThemeData`:

```dart
MaterialApp(
  theme: ThemeData(
    extensions: [
      const PaneThemeData(
        resizerColor: Color(0xFF252526),
        resizerHoverColor: Color(0xFF007ACC),
        resizerFocusedColor: Color(0xFF005A9E),
        resizerThickness: 1.0,
        tabHeaderColor: Color(0xFF2D2D2D),
        tabBackground: Color(0xFF1E1E1E),
        tabSelectedBackground: Color(0xFF1E1E1E),
        tabLabelColor: Color(0xFF969696),
        tabSelectedLabelColor: Colors.white,
      ),
    ],
  ),
  home: MyApp(),
)
```

Alternatively, wrap your layout with `PaneTheme` for localized theming. You can also opt into the pointer-tracking glow hover effect with `ResizerHoverEffect.glow`:

```dart
PaneTheme(
  data: const PaneThemeData(
    resizerColor: Color(0xFF252526),
    resizerHoverColor: Color(0xFF007ACC),
    resizerThickness: 1.0,
    resizerHitTestThickness: 10.0,
    resizerHoverEffect: ResizerHoverEffect.glow,
  ),
  child: IdeLayout(...),
)
```

For custom split layouts outside `MultiPane`, `PaneFlex`, `ResizerWrapper`, and `Resizer` are exported directly so resizers inherit `PaneTheme`, hit-test before adjacent panes, and paint on top.

## Additional information

Check out the `example` directory for a complete IDE implementation that demonstrates how to build a JetBrains Fleet-like UI with the modern "Islands UI" design, featuring floating panels with rounded corners, file trees, and syntax highlighting placeholders using `IdeLayout`.

## Contributions

Contributions are welcome! If you find a bug or want a feature, please open an issue or submit a pull request.
