import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../protocol/protocol.dart';
import 'number_mask.dart';

/// Content extracted by Android's NotificationListenerService. This object is deliberately never
/// interpolated into logs: titles, body, app name/id and keys are private notification content.
class AndroidNotification {
  const AndroidNotification({
    required this.key,
    required this.appId,
    this.appName,
    this.title,
    this.subtitle,
    this.body,
    this.timestampMs,
    this.androidCategory,
    this.importance = 3,
    this.silent = false,
    this.ongoing = false,
    this.groupSummary = false,
    this.selfTest = false,
    this.preExisting = false,
    this.hasPositiveAction = false,
    this.hasNegativeAction = false,
  });

  factory AndroidNotification.fromMap(Map<Object?, Object?> map) => AndroidNotification(
    key: map['key']! as String,
    appId: map['appId']! as String,
    appName: map['appName'] as String?,
    title: map['title'] as String?,
    subtitle: map['subtitle'] as String?,
    body: map['body'] as String?,
    timestampMs: map['timestampMs'] as int?,
    androidCategory: map['category'] as String?,
    importance: map['importance'] as int? ?? 3,
    silent: map['silent'] as bool? ?? false,
    ongoing: map['ongoing'] as bool? ?? false,
    groupSummary: map['groupSummary'] as bool? ?? false,
    selfTest: map['selfTest'] as bool? ?? false,
    preExisting: map['preExisting'] as bool? ?? false,
    hasPositiveAction: map['hasPositiveAction'] as bool? ?? false,
    hasNegativeAction: map['hasNegativeAction'] as bool? ?? false,
  );

  final String key;
  final String appId;
  final String? appName;
  final String? title;
  final String? subtitle;
  final String? body;
  final int? timestampMs;
  final String? androidCategory;
  final int importance;
  final bool silent;
  final bool ongoing;
  final bool groupSummary;

  /// Posted by this app's "send a test notification"; the only own notification that is forwarded.
  final bool selfTest;
  final bool preExisting;
  final bool hasPositiveAction;
  final bool hasNegativeAction;

  /// [mask] hides numbers of 4+ digits in title, subtitle and body before they leave the phone
  /// (`maskNumbers`); the app name is left alone.
  Map<String, Object> toProtocolFields({bool mask = false}) => {
    'key': protocolKey(key),
    // `app_id` is an identifier, not text: the contract only permits truncating text fields.
    'app_id': appId,
    'app_name': ?truncateTextUtf8(appName, _limit('app_name')),
    'title': ?truncateTextUtf8(_text(title, mask), _limit('title')),
    'subtitle': ?truncateTextUtf8(_text(subtitle, mask), _limit('subtitle')),
    'body': ?truncateTextUtf8(_text(body, mask), _limit('body')),
    if (timestampMs != null && timestampMs! > 0) 'timestamp': timestampMs! ~/ 1000,
    'category': mapAndroidCategory(androidCategory),
    'priority': mapAndroidImportance(importance),
    'flags':
        (silent ? NotifFlags.silent : 0) |
        (importance >= 4 ? NotifFlags.important : 0) |
        (preExisting ? NotifFlags.preExisting : 0) |
        (hasPositiveAction ? NotifFlags.positiveAction : 0) |
        (hasNegativeAction ? NotifFlags.negativeAction : 0),
  };

  static String? _text(String? value, bool mask) =>
      mask && value != null ? maskNumbers(value) : value;

  static int _limit(String name) => messageSpecs[MsgType.notifPost]!.fieldByName(name)!.maxLen!;
}

/// Truncates by UTF-8 bytes, never in the middle of a scalar value (protocol.md §6.1).
String? truncateTextUtf8(String? value, int maxBytes) {
  if (value == null || value.isEmpty) return null;
  return utf8.decode(truncateUtf8(value, maxBytes));
}

/// Android's StatusBarNotification key is opaque. A 64-byte SHA-256 hex digest is stable and fits
/// the wire field exactly when the original key does not.
String protocolKey(String key) =>
    utf8.encode(key).length <= 64 ? key : sha256.convert(utf8.encode(key)).toString();

int mapAndroidImportance(int importance) => switch (importance) {
  <= 2 => Priority.low,
  3 => Priority.normal,
  4 => Priority.high,
  _ => Priority.urgent,
};

/// Android Notification.CATEGORY_* strings to the shared ANCS-compatible registry enum.
int mapAndroidCategory(String? category) => switch (category) {
  'call' => Category.incomingCall,
  'missed_call' => Category.missedCall,
  'voicemail' => Category.voicemail,
  'social' => Category.social,
  'event' || 'reminder' || 'alarm' => Category.schedule,
  'email' => Category.email,
  'news' => Category.news,
  'health' => Category.healthAndFitness,
  'finance' => Category.businessAndFinance,
  'location_sharing' || 'navigation' => Category.location,
  'recommendation' || 'promo' => Category.entertainment,
  _ => Category.other,
};
