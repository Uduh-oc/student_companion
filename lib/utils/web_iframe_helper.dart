import 'package:flutter/material.dart';
import 'web_iframe_mobile.dart'
    if (dart.library.html) 'web_iframe_web.dart';

Widget buildDriveIframe(String rawUrl) {
  return getIframeWidget(rawUrl);
}