import 'image_save_logic.dart';

/// Non-web fallback: nothing to prepare.
Future<void> prepareImage(String imageUrl, String fileName) async {}

/// Non-web fallback: saves nothing.
Future<SaveOutcome> saveImage(String imageUrl, String fileName) async =>
    SaveOutcome.failed;
