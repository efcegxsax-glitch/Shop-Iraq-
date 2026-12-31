import 'package:flutter/painting.dart';

/// Browser: its own cache keeps the file (the server marks it immutable).
ImageProvider photoFile(String url) => NetworkImage(url);
