/// Model data pengguna (entitas `users` pada rancangan basis data Tahap 2).
///
/// Kata sandi TIDAK disimpan pada model ini maupun pada objek yang
/// dipertukarkan dengan UI (NF-05) - hanya disimpan sebagai hash pada
/// lapisan penyimpanan (lihat [AuthService]).
class AppUser {
  final String id;
  final String name;
  final String email;

  const AppUser({required this.id, required this.name, required this.email});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
    );
  }
}
