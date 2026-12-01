import 'dart:convert';

import 'package:web/web.dart' as web;

import '../api/staff_session_client.dart';

/// The `localStorage` key, restaurant origin only (the customer origin is a
/// different `localStorage`).
const _key = 'food_orders_staff_session';

/// Returns the session saved by [writeStoredStaffSession], or `null` when
/// nothing is saved, the browser refuses access, or the stored value is
/// unreadable or malformed. Does not check expiry; the caller does. An
/// unreadable or malformed stored value is removed (there is nothing useful
/// to keep), the same as an expired one the caller finds; a browser that
/// refuses the removal is ignored.
StaffSession? readStoredStaffSession() {
  final String? raw;
  try {
    raw = web.window.localStorage.getItem(_key);
  } on Object {
    return null;
  }
  if (raw == null) return null;
  StaffSession? session;
  try {
    session = StaffSession.tryFromJson(jsonDecode(raw));
  } on FormatException {
    session = null;
  }
  if (session == null) writeStoredStaffSession(null);
  return session;
}

/// Saves [session], or removes the stored value when `session` is `null`. A
/// browser that refuses the write is ignored: the session then lives only in
/// memory, until reload.
void writeStoredStaffSession(StaffSession? session) {
  try {
    if (session == null) {
      web.window.localStorage.removeItem(_key);
    } else {
      web.window.localStorage.setItem(_key, jsonEncode(session.toJson()));
    }
  } on Object {
    // Storage blocked or full: keep working without persistence.
  }
}
