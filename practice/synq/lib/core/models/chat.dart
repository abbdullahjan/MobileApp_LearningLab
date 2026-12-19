/// A single chat conversation entry shown in the chats list.
class Chat {
  final String id;
  final String name;
  final String initials;
  final String lastFileName;

  /// Last text message preview (empty string when last message was a file).
  final String lastText;

  final String time;
  final bool isNearby;
  final int unreadCount;

  const Chat({
    required this.id,
    required this.name,
    required this.initials,
    required this.lastFileName,
    this.lastText = '',
    required this.time,
    required this.isNearby,
    this.unreadCount = 0,
  });
}

/// A nearby device visible on the local network.
class NearbyDevice {
  final String id;
  final String name;
  final String initials;
  final String deviceType;
  final bool isAvailable;

  const NearbyDevice({
    required this.id,
    required this.name,
    required this.initials,
    required this.deviceType,
    required this.isAvailable,
  });
}
