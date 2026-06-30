import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../widgets/moderator_layout.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _selectedPeriod = 'This Month';
  
  int _totalBookings = 0;
  int _completedWashes = 0;
  int _cancellations = 0;
  int _feedbackCount = 0;
  double _avgRating = 0;
  List<Map<String, dynamic>> _centersList = [];
  List<Map<String, dynamic>> _topServicesList = [];
  List<Map<String, dynamic>> _ratingsList = [];
  final List<String> _periods = [
    'Today',
    'This Week',
    'This Month',
    'Last Month',
    'Custom Range',
  ];

  Future<void> _exportPdf(String reportName) async {
    try {
      final pdf = pw.Document();
      
      pdf.addPage(
        pw.MultiPage(
          build: (pw.Context context) {
            return [
              pw.Header(
                level: 0,
                child: pw.Text('Smart Car Wash - $reportName', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Text('Report Period: $_selectedPeriod', style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
              pw.SizedBox(height: 20),
              
              // KPIs
              pw.Text('Key Performance Indicators', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _buildPdfKpi('Total Bookings', '$_totalBookings'),
                  _buildPdfKpi('Completed Washes', '$_completedWashes'),
                  _buildPdfKpi('Cancellations', '$_cancellations'),
                  _buildPdfKpi('Feedback Received', '$_feedbackCount'),
                  _buildPdfKpi('Avg Rating', '${_avgRating.toStringAsFixed(1)}/5.0'),
                ],
              ),
              pw.SizedBox(height: 30),
              
              // Centers Table
              pw.Text('Bookings by Center', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.Divider(),
              pw.Table.fromTextArray(
                headers: ['Center Name', 'Bookings'],
                data: _centersList.map((c) => [c['name'].toString(), c['bookings'].toString()]).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellAlignment: pw.Alignment.centerLeft,
              ),
              pw.SizedBox(height: 30),
              
              // Services Table
              pw.Text('Top Services', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.Divider(),
              pw.Table.fromTextArray(
                headers: ['Service Name', 'Bookings', 'Rating'],
                data: _topServicesList.map((s) => [s['name'].toString(), s['bookings'].toString(), s['rating'].toString()]).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellAlignment: pw.Alignment.centerLeft,
              ),
            ];
          },
        ),
      );
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: '${reportName.replaceAll(' ', '_')}_$_selectedPeriod.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating PDF: $e')),
        );
      }
    }
  }

  pw.Widget _buildPdfKpi(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 4),
        pw.Text(value, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  void _exportCsv(String reportName) async {
    try {
      String csv = '';
      if (reportName.contains('Bookings') || reportName.contains('Full')) {
        csv += 'KPIs\n';
        csv += 'Total Bookings,Completed Washes,Cancellations,Feedback Received,Avg Rating\n';
        csv += '$_totalBookings,$_completedWashes,$_cancellations,$_feedbackCount,${_avgRating.toStringAsFixed(1)}\n\n';
        
        csv += 'Bookings by Center\n';
        csv += 'Center Name,Bookings\n';
        for (var c in _centersList) {
          csv += '${c['name']},${c['bookings']}\n';
        }
      } else if (reportName.contains('Feedback')) {
        csv += 'Rating Breakdown\n';
        csv += 'Stars,Count,Percentage\n';
        for (var r in _ratingsList) {
          csv += '${r['stars']},${r['count']},${((r['pct'] as double)*100).toStringAsFixed(1)}%\n';
        }
      }
      
      final bytes = Uint8List.fromList(utf8.encode(csv));
      final filename = '${reportName.replaceAll(' ', '_')}_$_selectedPeriod.csv';

      await Printing.sharePdf(
        bytes: bytes,
        filename: filename,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$reportName CSV successfully exported!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating CSV: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ModeratorLayout(
      currentRoute: '/mod/reports',
      child: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('bookings').snapshots(),
        builder: (context, bookingsSnap) {
          return StreamBuilder<QuerySnapshot>(
            stream: _db.collection('feedbacks').snapshots(),
            builder: (context, feedbacksSnap) {
              return StreamBuilder<QuerySnapshot>(
                stream: _db.collection('car_wash_centers').snapshots(),
                builder: (context, centersSnap) {
                  if (bookingsSnap.hasError || feedbacksSnap.hasError || centersSnap.hasError) {
                    return const Center(child: Text("Error loading data"));
                  }
                  if (!bookingsSnap.hasData || !feedbacksSnap.hasData || !centersSnap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allBookings = bookingsSnap.data!.docs;
                  final allFeedbacks = feedbacksSnap.data!.docs;
                  final allCenters = centersSnap.data!.docs;
                  
                  final centerNames = <String, String>{};
                  for (var c in allCenters) {
                    final data = c.data() as Map<String, dynamic>;
                    centerNames[c.id] = data['centerName'] ?? 'Unknown Center';
                  }

                  DateTime now = DateTime.now();
                  DateTime startDate = DateTime(2000);
                  DateTime endDate = DateTime(2100);

                  if (_selectedPeriod == 'Today') {
                    startDate = DateTime(now.year, now.month, now.day);
                    endDate = startDate.add(const Duration(days: 1));
                  } else if (_selectedPeriod == 'This Week') {
                    startDate = now.subtract(Duration(days: now.weekday - 1));
                    startDate = DateTime(startDate.year, startDate.month, startDate.day);
                    endDate = startDate.add(const Duration(days: 7));
                  } else if (_selectedPeriod == 'This Month') {
                    startDate = DateTime(now.year, now.month, 1);
                    endDate = DateTime(now.year, now.month + 1, 1);
                  } else if (_selectedPeriod == 'Last Month') {
                    startDate = DateTime(now.year, now.month - 1, 1);
                    endDate = DateTime(now.year, now.month, 1);
                  }

                  var periodBookings = allBookings.where((b) {
                    final data = b.data() as Map<String, dynamic>;
                    if (data['createdAt'] == null) return false;
                    DateTime dt = (data['createdAt'] as Timestamp).toDate();
                    return dt.isAfter(startDate) && dt.isBefore(endDate);
                  }).toList();

                  var periodFeedbacks = allFeedbacks.where((f) {
                    final data = f.data() as Map<String, dynamic>;
                    if (data['createdAt'] == null) return false;
                    DateTime dt = (data['createdAt'] as Timestamp).toDate();
                    return dt.isAfter(startDate) && dt.isBefore(endDate);
                  }).toList();

                  int totalBookings = periodBookings.length;
                  int completedWashes = periodBookings.where((b) {
                    final data = b.data() as Map<String, dynamic>;
                    return (data['status'] ?? '').toString().toLowerCase() == 'completed';
                  }).length;
                  int cancellations = periodBookings.where((b) {
                    final data = b.data() as Map<String, dynamic>;
                    return (data['status'] ?? '').toString().toLowerCase() == 'cancelled';
                  }).length;
                  int feedbackCount = periodFeedbacks.length;

                  double avgRating = 0;
                  if (feedbackCount > 0) {
                    double sum = 0;
                    for (var f in periodFeedbacks) {
                      sum += ((f.data() as Map<String, dynamic>)['rating'] ?? 0).toDouble();
                    }
                    avgRating = sum / feedbackCount;
                  }

                  Map<String, int> centerCounts = {};
                  final colors = [const Color(0xFF6366F1), const Color(0xFF0EA5E9), const Color(0xFF10B981), const Color(0xFFF59E0B), const Color(0xFF8B5CF6), const Color(0xFF06B6D4)];
                  for (var b in periodBookings) {
                    String cId = (b.data() as Map<String, dynamic>)['centerId'] ?? 'unknown';
                    centerCounts[cId] = (centerCounts[cId] ?? 0) + 1;
                  }
                  int colorIdx = 0;
                  final centersList = centerCounts.entries.map((e) {
                    final color = colors[colorIdx % colors.length];
                    colorIdx++;
                    return {
                      'name': centerNames[e.key] ?? 'Unknown',
                      'bookings': e.value,
                      'color': color,
                    };
                  }).toList();
                  centersList.sort((a, b) => (b['bookings'] as int).compareTo(a['bookings'] as int));

                  Map<String, int> serviceCounts = {};
                  for (var b in periodBookings) {
                    String sName = (b.data() as Map<String, dynamic>)['serviceName'] ?? 'Standard Wash';
                    serviceCounts[sName] = (serviceCounts[sName] ?? 0) + 1;
                  }
                  final topServicesList = serviceCounts.entries.map((e) {
                    return {
                      'name': e.key,
                      'bookings': e.value,
                      'rating': avgRating.toStringAsFixed(1),
                    };
                  }).toList();
                  topServicesList.sort((a, b) => (b['bookings'] as int).compareTo(a['bookings'] as int));

                  Map<int, int> ratingCounts = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
                  for (var f in periodFeedbacks) {
                    int r = ((f.data() as Map<String, dynamic>)['rating'] ?? 0).toInt();
                    if (ratingCounts.containsKey(r)) {
                      ratingCounts[r] = ratingCounts[r]! + 1;
                    }
                  }
                  final ratingsList = [5, 4, 3, 2, 1].map((stars) {
                    int c = ratingCounts[stars]!;
                    return {
                      'stars': stars,
                      'count': c,
                      'pct': feedbackCount > 0 ? c / feedbackCount : 0.0,
                    };
                  }).toList();

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      _totalBookings = totalBookings;
                      _completedWashes = completedWashes;
                      _cancellations = cancellations;
                      _feedbackCount = feedbackCount;
                      _avgRating = avgRating;
                      _centersList = centersList;
                      _topServicesList = topServicesList;
                      _ratingsList = ratingsList;
                    }
                  });

                  return Column(
                    children: [
          // Top bar
          Container(
            height: 56,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                const Icon(Icons.bar_chart_outlined,
                    size: 18, color: Color(0xFF10B981)),
                const SizedBox(width: 10),
                const Text(
                  'Generate Reports',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                // Period selector
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedPeriod,
                      isDense: true,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                      items: _periods
                          .map((p) => DropdownMenuItem(
                                value: p,
                                child: Text(p),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedPeriod = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () => _exportPdf('Full Report'),
                  icon: const Icon(Icons.download_outlined, size: 15),
                  label: const Text('Export PDF'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Period badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Report Period: $_selectedPeriod',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF166534),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Data auto-refreshes every 5 minutes',
                        style: TextStyle(
                            fontSize: 11, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // KPI Summary row
                  _buildKpiRow(totalBookings, completedWashes, cancellations, feedbackCount, avgRating),
                  const SizedBox(height: 24),
                  // Two columns: charts + top services table
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          flex: 3, child: _buildBookingsByCenter(centersList)),
                      const SizedBox(width: 20),
                      Expanded(
                          flex: 2, child: _buildTopServicesTable(topServicesList)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Bottom row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                          flex: 2, child: _buildRatingsBreakdown(ratingsList)),
                      const SizedBox(width: 20),
                      Expanded(
                          flex: 3,
                          child: _buildExportOptions()),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
      },
      );
      },
      );
      },
      ),
    );
  }

  Widget _buildKpiRow(int totalBookings, int completedWashes, int cancellations, int feedbackCount, double avgRating) {
    final kpis = [
      {
        'label': 'TOTAL BOOKINGS',
        'value': '$totalBookings',
        'change': '',
        'positive': true,
        'icon': Icons.calendar_today_outlined,
        'color': const Color(0xFF6366F1),
      },
      {
        'label': 'COMPLETED WASHES',
        'value': '$completedWashes',
        'change': totalBookings > 0 ? '${((completedWashes / totalBookings) * 100).toStringAsFixed(0)}% rate' : '0% rate',
        'positive': true,
        'icon': Icons.check_circle_outlined,
        'color': const Color(0xFF10B981),
      },
      {
        'label': 'CANCELLATIONS',
        'value': '$cancellations',
        'change': totalBookings > 0 ? '${((cancellations / totalBookings) * 100).toStringAsFixed(0)}%' : '0%',
        'positive': false,
        'icon': Icons.cancel_outlined,
        'color': const Color(0xFFEF4444),
      },
      {
        'label': 'FEEDBACK RECEIVED',
        'value': '$feedbackCount',
        'change': '${avgRating.toStringAsFixed(1)}★ avg',
        'positive': avgRating >= 4.0,
        'icon': Icons.star_outline,
        'color': const Color(0xFFF59E0B),
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        mainAxisExtent: 110,
      ),
      itemCount: kpis.length,
      itemBuilder: (context, i) {
        final k = kpis[i];
        final color = k['color'] as Color;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(k['label'] as String,
                      style: const TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.6)),
                  Icon(k['icon'] as IconData, color: color, size: 16),
                ],
              ),
              Text(k['value'] as String,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A))),
              if ((k['change'] as String).isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: (k['positive'] as bool)
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(k['change'] as String,
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: (k['positive'] as bool)
                              ? const Color(0xFF166534)
                              : const Color(0xFF991B1B))),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBookingsByCenter(List<Map<String, dynamic>> centers) {
    int maxBookings = centers.isNotEmpty ? centers.first['bookings'] as int : 1;
    if (maxBookings == 0) maxBookings = 1;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bookings by Center',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A))),
          const SizedBox(height: 4),
          const Text('Total booking volume per wash location',
              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          const SizedBox(height: 20),
          ...centers.map((c) {
            final pct = (c['bookings'] as int) / maxBookings;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(c['name'] as String,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF334155)),
                        overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Stack(children: [
                      Container(
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: pct,
                        child: Container(
                          height: 20,
                          decoration: BoxDecoration(
                            color: (c['color'] as Color).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                                color: (c['color'] as Color).withOpacity(0.5)),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 32,
                    child: Text('${c['bookings']}',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A))),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTopServicesTable(List<Map<String, dynamic>> services) {
    final topServices = services.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Top Services',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A))),
          const SizedBox(height: 4),
          const Text('By booking volume',
              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          const SizedBox(height: 16),
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 8),
            child: const Row(
              children: [
                Expanded(
                    flex: 4,
                    child: Text('SERVICE',
                        style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                            letterSpacing: 0.6))),
                Expanded(
                    flex: 3,
                    child: Text('BOOKINGS',
                        style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                            letterSpacing: 0.6))),
                Expanded(
                    flex: 2,
                    child: Text('★',
                        style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B)))),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          ...topServices.asMap().entries.map((entry) {
            final i = entry.key;
            final s = entry.value;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Row(children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1)
                                  .withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Center(
                              child: Text('${i + 1}',
                                  style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF6366F1))),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(s['name'] as String,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF334155))),
                          ),
                        ]),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text('${s['bookings']}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A))),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(s['rating'] as String,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFFBBF24))),
                      ),
                    ],
                  ),
                ),
                if (i < topServices.length - 1)
                  const Divider(
                      height: 1, color: Color(0xFFF1F5F9)),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildRatingsBreakdown(List<Map<String, dynamic>> ratings) {

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Rating Breakdown',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A))),
          const SizedBox(height: 4),
          const Text('Distribution of customer ratings',
              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          const SizedBox(height: 20),
          ...ratings.map((r) {
            Color barColor = (r['stars'] as int) >= 4
                ? const Color(0xFF10B981)
                : (r['stars'] as int) == 3
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFFEF4444);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Row(
                    children: List.generate(
                      r['stars'] as int,
                      (_) => const Icon(Icons.star,
                          size: 11, color: Color(0xFFFBBF24)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Stack(children: [
                      Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: r['pct'] as double,
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 24,
                    child: Text('${r['count']}',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF334155))),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildExportOptions() {
    final exports = [
      {
        'title': 'Bookings Report',
        'desc': 'All booking records with status breakdown',
        'icon': Icons.calendar_month_outlined,
        'color': const Color(0xFF6366F1),
        'format': 'CSV / PDF',
      },
      {
        'title': 'Center Performance',
        'desc': 'Bay utilization & throughput per center',
        'icon': Icons.store_outlined,
        'color': const Color(0xFF0EA5E9),
        'format': 'PDF',
      },
      {
        'title': 'Customer Feedback',
        'desc': 'All ratings & comments export',
        'icon': Icons.rate_review_outlined,
        'color': const Color(0xFFF59E0B),
        'format': 'CSV',
      },
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Export Reports',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A))),
          const SizedBox(height: 4),
          Text(
              'Generate and download data exports for $_selectedPeriod',
              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          const SizedBox(height: 16),
          ...exports.map((e) {
            final color = e['color'] as Color;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(e['icon'] as IconData,
                        color: color, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e['title'] as String,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A))),
                        Text(e['desc'] as String,
                            style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF94A3B8))),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(e['format'] as String,
                        style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 10),
                  (e['format'] as String).contains('/')
                      ? PopupMenuButton<String>(
                          tooltip: 'Download options',
                          child: const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Icon(Icons.download_outlined,
                                size: 18, color: Color(0xFF6366F1)),
                          ),
                          onSelected: (val) {
                            if (val == 'PDF') {
                              _exportPdf(e['title'] as String);
                            } else {
                              _exportCsv(e['title'] as String);
                            }
                          },
                          itemBuilder: (context) => (e['format'] as String)
                              .split(' / ')
                              .map((f) => PopupMenuItem(
                                    value: f,
                                    child: Text('Download as $f'),
                                  ))
                              .toList(),
                        )
                      : IconButton(
                          onPressed: () {
                            if ((e['format'] as String) == 'PDF') {
                              _exportPdf(e['title'] as String);
                            } else {
                              _exportCsv(e['title'] as String);
                            }
                          },
                          icon: const Icon(Icons.download_outlined,
                              size: 18, color: Color(0xFF6366F1)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
