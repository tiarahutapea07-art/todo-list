
import 'dart:convert';

/// Model data pengguna yang menyimpan informasi profil akun.
class UserModel {
  final String? uid;
  final String name;
  final String email;
  final String phone;
  final String bio;
  final String avatarUrl;

  /// Membuat instance [UserModel] dengan nilai default untuk phone, bio, dan avatar.
  UserModel({
    this.uid,
    required this.name,
    required this.email,
    this.phone = '',
    this.bio = 'Productivity enthusiast & task master',
    this.avatarUrl = 'https://i.pravatar.cc/150?img=3',
  });

  /// Membuat salinan [UserModel] dengan memperbarui hanya field yang diberikan.
  UserModel copyWith({
    String? uid,
    String? name,
    String? email,
    String? phone,
    String? bio,
    String? avatarUrl,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }

  /// Mengonversi objek [UserModel] menjadi Map untuk disimpan ke Firestore atau JSON.
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'name': name,
      'email': email,
      'phone': phone,
      'bio': bio,
      'avatarUrl': avatarUrl,
    };
  }

  /// Membuat instance [UserModel] dari data Map (misalnya dari Firestore atau JSON).
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      uid: map['uid'],
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      phone: map['phone'] ?? '',
      bio: map['bio'] ?? 'Productivity enthusiast & task master',
      avatarUrl: map['avatarUrl'] ??
          'https://i.pravatar.cc/150?img=3',
    );
  }

  /// Mengonversi objek [UserModel] menjadi string JSON untuk penyimpanan lokal.
  String toJson() => json.encode(toMap());

  /// Membuat instance [UserModel] dari string JSON yang tersimpan secara lokal.
  factory UserModel.fromJson(String source) =>
      UserModel.fromMap(json.decode(source));
}
