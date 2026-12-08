import 'package:material_ui/material_ui.dart';

import 'package:abwarehouse/api.dart';
import 'package:abwarehouse/app_theme.dart';
import 'package:abwarehouse/ui_kit.dart';

/// Riwayat -- daftar item yang udah diunggah user ini (terbaru di atas).
class RiwayatPage extends StatefulWidget {
  const RiwayatPage({super.key, required this.dcNama});

  final String dcNama;

  @override
  State<RiwayatPage> createState() => RiwayatPageState();
}

class RiwayatPageState extends State<RiwayatPage> {
  bool loading = true;
  bool online = true;
  List<Map<String, dynamic>> entries = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      // Hitungan terakhir yang diinput user ini (endpoint khusus app HP).
      final data = await Api.instance.get(
        '/api/wh/my-counts',
        query: {'limit': 100},
      );
      entries = [
        for (final r in data['items'] as List)
          {
            'barcode': r['barcode'],
            'qty_fisik': r['qty'],
            'updated_at': r['updated_at'],
            '_produk': r['name'],
            '_sector': '${r['zone']} - ${r['sector']}',
            '_sesi': r['session_name'],
          },
      ];
      online = true;
    } catch (e) {
      debugPrint('Gagal load riwayat: $e');
      online = false;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PageHeader(sub: widget.dcNama, title: 'Riwayat', online: online),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.sm,
                AppSpace.md,
                AppSpace.lg,
              ),
              children: [
                if (loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 160),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Item yang Kamu Unggah',
                          style: AppText.titleMd(),
                        ),
                      ),
                      Text('${entries.length} item', style: AppText.labelSm()),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  if (entries.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Text(
                        online
                            ? 'Belum ada item yang kamu unggah.'
                            : 'Gagal memuat riwayat. Tarik ke bawah buat coba lagi.',
                        textAlign: TextAlign.center,
                        style: AppText.bodyMd(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            if (i > 0)
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: AppSpace.md,
                                ),
                                color: AppColors.outlineVariant.withValues(
                                  alpha: .6,
                                ),
                              ),
                            _row(entries[i]),
                          ],
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(Map<String, dynamic> e) {
    final d = AppDate.parse(e['updated_at']);
    final qty = e['qty_fisik'];
    final meta = [
      if ((e['_sector'] ?? '').toString().isNotEmpty) e['_sector'],
      if ((e['_sesi'] ?? '').toString().isNotEmpty) e['_sesi'],
      if (d != null) '${AppDate.tanggal(d)} ${AppDate.jam(d)}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (e['_produk'] ?? e['barcode']).toString(),
                  style: AppText.titleMd(),
                ),
                Text(meta, style: AppText.bodySm()),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            qty is num && qty == qty.roundToDouble()
                ? qty.toInt().toString()
                : '$qty',
            style: AppText.monoSm(color: AppColors.secondary),
          ),
        ],
      ),
    );
  }
}
