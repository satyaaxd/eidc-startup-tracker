import 'dart:js_interop';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

@JS('renderCollegeLogin')
external void _render(
  web.HTMLDivElement host,
  String client,
  String domain,
  String nonce,
  int width,
  JSFunction callback,
);

Widget googleButton(
  Map<String, dynamic> config,
  ValueChanged<String> callback,
) => LayoutBuilder(
  builder: (_, box) {
    final width = box.maxWidth.clamp(200, 400).floor();
    final domains = config['domains'] as List;
    return SizedBox(
      height: 44,
      child: HtmlElementView.fromTagName(
        key: ValueKey((config['nonce'], width)),
        tagName: 'div',
        onElementCreated: (element) => _render(
          element as web.HTMLDivElement,
          config['client'],
          domains.length == 1 ? domains.single : '*',
          config['nonce'],
          width,
          ((JSString token) => callback(token.toDart)).toJS,
        ),
      ),
    );
  },
);
