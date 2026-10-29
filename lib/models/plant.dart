/// Model data tanaman (entitas `plants` pada rancangan basis data Tahap 2).
class Plant {
  final String id;
  final String name;

  const Plant({required this.id, required this.name});

  factory Plant.fromJson(Map<String, dynamic> json) {
    return Plant(
      id: json['id'] as String,
      name: json['name'] as String,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}
