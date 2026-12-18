/// A group sharing room.
class Room {
  final String id;
  final String name;
  final String ownerId;
  final List<String> memberIds;
  final DateTime createdAt;

  const Room({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.memberIds,
    required this.createdAt,
  });

  bool isMember(String deviceId) =>
      deviceId == ownerId || memberIds.contains(deviceId);

  bool isOwner(String deviceId) => deviceId == ownerId;

  Room copyWith({
    String? name,
    List<String>? memberIds,
  }) => Room(
    id: id,
    name: name ?? this.name,
    ownerId: ownerId,
    memberIds: memberIds ?? this.memberIds,
    createdAt: createdAt,
  );
}
