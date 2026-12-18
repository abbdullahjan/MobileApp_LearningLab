/// Transfer status of a file bubble in a conversation.
enum TransferStatus {
  /// Incoming file ready to be downloaded.
  readyToReceive,

  /// File has been successfully received by this device.
  received,

  /// Outgoing file is currently transferring (progress 0.0–1.0).
  sending,

  /// Outgoing file has been delivered.
  delivered,

  /// Transfer failed; the user can retry.
  failed,

  /// A transfer that was active when the application stopped.
  interrupted,
}

/// A single file message in a conversation.
class Message {
  final String id;
  final bool isOutgoing;
  final String fileName;
  final String fileSize;
  final String fileExt;
  final String time;
  final TransferStatus status;

  /// Progress value 0.0–1.0, only meaningful when [status] is [TransferStatus.sending].
  final double progress;
  final String? localPath;
  final DateTime? timestamp;

  const Message({
    required this.id,
    required this.isOutgoing,
    required this.fileName,
    required this.fileSize,
    required this.fileExt,
    required this.time,
    required this.status,
    this.progress = 0.0,
    this.localPath,
    this.timestamp,
  });

  /// Returns a copy with updated fields.
  Message copyWith({
    TransferStatus? status,
    double? progress,
    String? fileName,
    String? fileSize,
    String? fileExt,
    String? time,
    String? localPath,
  }) {
    return Message(
      id: id,
      isOutgoing: isOutgoing,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      fileExt: fileExt ?? this.fileExt,
      time: time ?? this.time,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      localPath: localPath ?? this.localPath,
      timestamp: timestamp,
    );
  }
}

/// A file item shown in the File Selection screen.
class SelectableFile {
  final String id;
  final String name;
  final String size;
  final String ext;
  final String date;
  final String category; // 'Photos', 'Videos', 'Docs', 'APKs', 'Other'
  final String? localPath;

  const SelectableFile({
    required this.id,
    required this.name,
    required this.size,
    required this.ext,
    required this.date,
    required this.category,
    this.localPath,
  });
}
