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

/// Type of a conversation message.
enum MessageType {
  /// A file transfer (original behaviour).
  file,

  /// Plain text message.
  text,
}

/// Delivery / read receipt for outgoing messages.
enum DeliveryStatus {
  /// Being sent right now.
  sending,

  /// Handed off to the recipient's device.
  sent,

  /// Recipient's app confirmed storage.
  delivered,

  /// Recipient opened the conversation after this message arrived.
  read,

  /// Could not be delivered.
  failed,
}

/// A single message in a conversation — either a file transfer or a text chat
/// message.  New fields are nullable/defaulted so existing DB rows continue to
/// deserialise correctly.
class Message {
  final String id;
  final bool isOutgoing;
  final MessageType messageType;

  // ── File-transfer fields (messageType == file) ────────────────────────────
  final String fileName;
  final String fileSize;
  final String fileExt;
  final TransferStatus status;

  /// Progress value 0.0–1.0, only meaningful when [status] is [TransferStatus.sending].
  final double progress;

  /// Current measured transfer speed in bytes/second (0 when not transferring).
  final double speedBytesPerSec;
  final double averageBytesPerSec;
  final int transferredBytes;
  final int totalBytes;
  final int elapsedMilliseconds;

  /// Estimated remaining seconds (null when not calculable).
  final int? etaSeconds;

  final String? localPath;

  /// SHA-256 hex of the transferred file (populated on receive completion).
  final String? fileHash;

  // ── Text / chat fields (messageType == text) ──────────────────────────────
  /// For text messages: the message body.
  /// For file messages: an optional caption attached to the file.
  final String? textContent;

  /// ID of the message this one replies to (null = no reply).
  final String? replyToId;

  /// Snapshot of the replied-to message for display (not retransmitted).
  final String? replyToPreview;

  // ── Delivery receipt ──────────────────────────────────────────────────────
  final DeliveryStatus deliveryStatus;

  // ── Common ────────────────────────────────────────────────────────────────
  final String time;
  final DateTime? timestamp;

  const Message({
    required this.id,
    required this.isOutgoing,
    this.messageType = MessageType.file,
    required this.fileName,
    required this.fileSize,
    required this.fileExt,
    required this.time,
    required this.status,
    this.progress = 0.0,
    this.speedBytesPerSec = 0.0,
    this.averageBytesPerSec = 0.0,
    this.transferredBytes = 0,
    this.totalBytes = 0,
    this.elapsedMilliseconds = 0,
    this.etaSeconds,
    this.localPath,
    this.fileHash,
    this.textContent,
    this.replyToId,
    this.replyToPreview,
    this.deliveryStatus = DeliveryStatus.sending,
    this.timestamp,
  });

  /// Returns a copy with updated fields.
  Message copyWith({
    TransferStatus? status,
    double? progress,
    double? speedBytesPerSec,
    double? averageBytesPerSec,
    int? transferredBytes,
    int? totalBytes,
    int? elapsedMilliseconds,
    int? etaSeconds,
    String? fileName,
    String? fileSize,
    String? fileExt,
    String? time,
    String? localPath,
    String? fileHash,
    String? textContent,
    String? replyToId,
    String? replyToPreview,
    DeliveryStatus? deliveryStatus,
    MessageType? messageType,
  }) {
    return Message(
      id: id,
      isOutgoing: isOutgoing,
      messageType: messageType ?? this.messageType,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      fileExt: fileExt ?? this.fileExt,
      time: time ?? this.time,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      averageBytesPerSec: averageBytesPerSec ?? this.averageBytesPerSec,
      transferredBytes: transferredBytes ?? this.transferredBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      elapsedMilliseconds: elapsedMilliseconds ?? this.elapsedMilliseconds,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      localPath: localPath ?? this.localPath,
      fileHash: fileHash ?? this.fileHash,
      textContent: textContent ?? this.textContent,
      replyToId: replyToId ?? this.replyToId,
      replyToPreview: replyToPreview ?? this.replyToPreview,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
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
