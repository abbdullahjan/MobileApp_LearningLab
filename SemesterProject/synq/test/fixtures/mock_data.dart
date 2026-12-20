import 'package:synq/core/models/chat.dart';
import 'package:synq/core/models/message.dart';

/// Static mock data used for UI development.
/// Replace with real LAN discovery and persistence in later sprints.
abstract final class MockData {
  // ── Chats ──────────────────────────────────────────────────────────────────

  static const List<Chat> chats = [
    Chat(
      id: '1',
      name: 'Ahmed',
      initials: 'A',
      lastFileName: 'Lecture Notes.pdf',
      time: '12:30 PM',
      isNearby: true,
      unreadCount: 2,
    ),
    Chat(
      id: '2',
      name: 'Abdullah Jan',
      initials: 'AJ',
      lastFileName: 'Project_Files.zip',
      time: '11:45 AM',
      isNearby: true,
    ),
    Chat(
      id: '3',
      name: 'Hamza',
      initials: 'H',
      lastFileName: '4 photos',
      time: 'Yesterday',
      isNearby: false,
    ),
    Chat(
      id: '4',
      name: 'Sara',
      initials: 'S',
      lastFileName: 'Trip_Video.mp4',
      time: 'Yesterday',
      isNearby: false,
    ),
    Chat(
      id: '5',
      name: 'Bilal',
      initials: 'B',
      lastFileName: 'Assignment.docx',
      time: 'Monday',
      isNearby: false,
    ),
  ];

  // ── Nearby devices ──────────────────────────────────────────────────────────

  static const List<NearbyDevice> nearbyDevices = [
    NearbyDevice(
      id: '1',
      name: 'Ahmed',
      initials: 'A',
      deviceType: 'Android phone',
      isAvailable: true,
    ),
    NearbyDevice(
      id: '2',
      name: 'Abdullah Jan',
      initials: 'AJ',
      deviceType: 'Android phone',
      isAvailable: true,
    ),
    NearbyDevice(
      id: '3',
      name: 'Hamza',
      initials: 'H',
      deviceType: 'Android phone',
      isAvailable: true,
    ),
    NearbyDevice(
      id: '4',
      name: 'Sara',
      initials: 'S',
      deviceType: 'Android phone',
      isAvailable: true,
    ),
  ];

  // ── Mock conversation messages ────────────────────────────────────────────

  static const List<Message> ahmedMessages = [
    Message(
      id: 'm1',
      isOutgoing: false,
      fileName: 'Lecture Notes.pdf',
      fileSize: '12.4 MB',
      fileExt: 'PDF',
      time: '10:30',
      status: TransferStatus.readyToReceive,
    ),
    Message(
      id: 'm2',
      isOutgoing: true,
      fileName: 'Trip_Photos.zip',
      fileSize: '240 MB',
      fileExt: 'ZIP',
      time: '10:32',
      status: TransferStatus.sending,
      progress: 0.75,
    ),
    Message(
      id: 'm3',
      isOutgoing: true,
      fileName: 'Murree_Trip.mp4',
      fileSize: '350 MB',
      fileExt: 'MP4',
      time: '10:34',
      status: TransferStatus.delivered,
    ),
    Message(
      id: 'm4',
      isOutgoing: false,
      fileName: 'Assignment.pdf',
      fileSize: '2.8 MB',
      fileExt: 'PDF',
      time: '10:36',
      status: TransferStatus.received,
    ),
    Message(
      id: 'm5',
      isOutgoing: true,
      fileName: 'Presentation.pptx',
      fileSize: '8.6 MB',
      fileExt: 'PPT',
      time: '10:38',
      status: TransferStatus.failed,
    ),
  ];

  // ── Mock selectable files ──────────────────────────────────────────────────

  static const List<SelectableFile> selectableFiles = [
    SelectableFile(
      id: 'f1',
      name: 'Lecture Notes.pdf',
      size: '12.4 MB',
      ext: 'PDF',
      date: 'Today',
      category: 'Docs',
    ),
    SelectableFile(
      id: 'f2',
      name: 'HCI Presentation.pptx',
      size: '8.6 MB',
      ext: 'PPT',
      date: 'Today',
      category: 'Docs',
    ),
    SelectableFile(
      id: 'f3',
      name: 'Assignment 03.docx',
      size: '2.1 MB',
      ext: 'DOC',
      date: 'Yesterday',
      category: 'Docs',
    ),
    SelectableFile(
      id: 'f4',
      name: 'Project_Files.zip',
      size: '240 MB',
      ext: 'ZIP',
      date: 'Yesterday',
      category: 'Other',
    ),
    SelectableFile(
      id: 'f5',
      name: 'Research Paper.pdf',
      size: '4.8 MB',
      ext: 'PDF',
      date: '2 days ago',
      category: 'Docs',
    ),
    SelectableFile(
      id: 'f6',
      name: 'Lab Manual.pdf',
      size: '6.2 MB',
      ext: 'PDF',
      date: '3 days ago',
      category: 'Docs',
    ),
    SelectableFile(
      id: 'f7',
      name: 'Campus_Photo.jpg',
      size: '3.1 MB',
      ext: 'JPG',
      date: '3 days ago',
      category: 'Photos',
    ),
    SelectableFile(
      id: 'f8',
      name: 'Trip_Video.mp4',
      size: '180 MB',
      ext: 'MP4',
      date: 'Last week',
      category: 'Videos',
    ),
    SelectableFile(
      id: 'f9',
      name: 'App_v2.apk',
      size: '24 MB',
      ext: 'APK',
      date: 'Last week',
      category: 'APKs',
    ),
  ];
}
