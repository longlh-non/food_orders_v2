/// Non-web fallback: there is no browser to save into.
bool get canSaveImage => false;

/// Non-web fallback: always fails without throwing.
Future<bool> saveImageFile(String imageUrl, String fileName) async => false;
