import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

Widget getIframeWidget(String rawUrl) {
  // Convert Drive /view link to embeddable /preview link
  String previewUrl = rawUrl;
  if (rawUrl.contains('/view')) {
    previewUrl = rawUrl.replaceAll('/view', '/preview');
  }

  // Generate unique view type key
  final String viewType = 'drive-iframe-${previewUrl.hashCode}';

  // Register platform iframe element
  ui_web.platformViewRegistry.registerViewFactory(
    viewType,
    (int viewId) => html.IFrameElement()
      ..src = previewUrl
      ..style.border = 'none'
      ..style.height = '100%'
      ..style.width = '100%',
  );

  return HtmlElementView(viewType: viewType);
}