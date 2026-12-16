import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  const UserModel({
    required this.uid,
    required this.name,
    required this.role,
    required this.hasAdmin,
    this.desc = '',
    this.contact = '',
    this.reminderInterval = 60,
    this.vibration = true,
    this.isDarkTheme = false,
    this.uiSize = 1,
  });

  final String uid;
  final String name;
  final String role;
  final bool hasAdmin;
  final String desc;
  final String contact;
  final int reminderInterval;
  final bool vibration;
  final bool isDarkTheme;
  final int uiSize;

  bool get isManager =>
      hasAdmin ||
      role.toLowerCase() == 'manager' ||
      role.toLowerCase() == 'manajer';

  bool get isEmployee =>
      !isManager &&
      (role.toLowerCase() == 'employee' || role.toLowerCase() == 'karyawan');

  bool get isGuest => !isManager && !isEmployee;

  String get roleLabel {
    if (isManager) return 'Manajer';
    if (isEmployee) return 'Karyawan';
    return 'Tamu';
  }

  double get uiScaleFactor => switch (uiSize) {
    0 => 0.9,
    2 => 1.15,
    _ => 1.0,
  };

  factory UserModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    return UserModel(
      uid: doc.id,
      name: data['name'] as String? ?? '',
      role: data['role'] as String? ?? 'guest',
      hasAdmin: data['has_admin'] as bool? ?? false,
      desc: data['desc'] as String? ?? '',
      contact: data['contact'] as String? ?? '',
      reminderInterval: (data['reminder_interval'] as num?)?.toInt() ?? 60,
      vibration: data['vibration'] as bool? ?? true,
      isDarkTheme: data['is_dark_theme'] as bool? ?? false,
      uiSize: (data['ui_size'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'role': role,
    'has_admin': hasAdmin,
    'desc': desc,
    'contact': contact,
    'reminder_interval': reminderInterval,
    'vibration': vibration,
    'is_dark_theme': isDarkTheme,
    'ui_size': uiSize,
  };

  UserModel copyWith({
    String? name, String? role, bool? hasAdmin, String? desc,
    String? contact, int? reminderInterval, bool? vibration,
    bool? isDarkTheme, int? uiSize,
  }) => UserModel(
    uid: uid,
    name: name ?? this.name,
    role: role ?? this.role,
    hasAdmin: hasAdmin ?? this.hasAdmin,
    desc: desc ?? this.desc,
    contact: contact ?? this.contact,
    reminderInterval: reminderInterval ?? this.reminderInterval,
    vibration: vibration ?? this.vibration,
    isDarkTheme: isDarkTheme ?? this.isDarkTheme,
    uiSize: uiSize ?? this.uiSize,
  );
}
