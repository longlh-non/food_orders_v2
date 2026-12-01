import '../api/staff_session_client.dart';

/// Non-web fallback: nothing is remembered.
StaffSession? readStoredStaffSession() => null;

/// Non-web fallback: does nothing.
void writeStoredStaffSession(StaffSession? session) {}
