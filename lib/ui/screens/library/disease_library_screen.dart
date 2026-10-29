import 'package:flutter/material.dart';

import '../../../core/constants.dart';
import '../../../data/disease_repository.dart';
import '../../../models/disease.dart';
import '../../../models/plant.dart';

/// Halaman Pustaka Penyakit (F-12, UC-10): sarana belajar mengenali
/// gejala, penyebab, dan penanganan penyakit daun secara mandiri.
class DiseaseLibraryScreen extends StatefulWidget {
  const DiseaseLibraryScreen({super.key});

  @override
  State<DiseaseLibraryScreen> createState() => _DiseaseLibraryScreenState();
}

class _DiseaseLibraryScreenState extends State<DiseaseLibraryScreen> {
  final _repository = DiseaseRepository();
  final _searchController = TextEditingController();
  Plant? _plantFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Disease> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    return _repository.getAllDiseases().where((d) {
      final matchesPlant = _plantFilter == null || d.plantId == _plantFilter!.id;
      final matchesQuery = query.isEmpty || d.name.toLowerCase().contains(query);
      return matchesPlant && matchesQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final plants = _repository.getPlants();

    return Scaffold(
      appBar: AppBar(title: const Text('Pustaka Penyakit')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Cari penyakit…',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Semua'),
                    selected: _plantFilter == null,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: _plantFilter == null ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _plantFilter = null),
                  ),
                  const SizedBox(width: 8),
                  ...plants.map((p) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(p.name),
                          selected: _plantFilter?.id == p.id,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: _plantFilter?.id == p.id ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => setState(() => _plantFilter = p),
                        ),
                      )),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                children: _filtered
                    .map((d) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ExpansionTile(
                            title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(_repository.findPlantById(d.plantId)?.name ?? '-'),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            expandedCrossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _kv('Gejala', d.symptoms),
                              _kv('Penyebab', d.causes),
                              _kv('Penanganan', d.treatment),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 14.5, color: Colors.black87),
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}
