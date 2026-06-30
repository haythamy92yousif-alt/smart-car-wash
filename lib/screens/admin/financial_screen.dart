import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/admin_layout.dart';
import '../../utils/file_downloader.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class FinancialReportsScreen extends StatefulWidget {
  const FinancialReportsScreen({super.key});

  @override
  State<FinancialReportsScreen> createState() => _FinancialReportsScreenState();
}

class _FinancialReportsScreenState extends State<FinancialReportsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _adminCenterId;
  String? _userAvatarUrl;

  String _currency = "\$";
  
  String _selectedMethodFilter = "All";
  DateTime? _selectedStartDate;
  DateTime? _selectedEndDate;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<QueryDocumentSnapshot> _filterTransactions(List<QueryDocumentSnapshot> docs) {
    return docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      
      // Method Filter
      if (_selectedMethodFilter != 'All') {
        final method = data['paymentMethod'] ?? 'unknown';
        final cName = data['customerName'] ?? '';
        final cId = data['userId'] ?? data['customerId'] ?? '';
        
        bool isWalkin = (method == 'cash') || (cName == 'Walk-in Customer' || cName.toString().toLowerCase().contains('walk')) || (cId.isEmpty && method == 'card');

        if (_selectedMethodFilter == 'Cash' && method != 'cash') return false;
        if (_selectedMethodFilter == 'QR Code' && method != 'qr_code') return false;
        if (_selectedMethodFilter == 'PayPal' && method != 'paypal') return false;
        if (_selectedMethodFilter == 'Online Payment' && method != 'online_payment') return false;
        
        if (_selectedMethodFilter == 'Card (In-Store)') {
          if (method != 'card' || !isWalkin) return false;
        }
        if (_selectedMethodFilter == 'Card (Online)') {
          if (method != 'card' || isWalkin) return false;
        }
      }
      
      // Search Filter
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final cName = (data['customerName'] ?? '').toString().toLowerCase();
        final cEmail = (data['customerEmail'] ?? '').toString().toLowerCase();
        final txnId = doc.id.toLowerCase();
        final bookingId = (data['bookingId'] ?? '').toString().toLowerCase();
        
        if (!cName.contains(query) && 
            !cEmail.contains(query) && 
            !txnId.contains(query) && 
            !bookingId.contains(query)) {
          return false;
        }
      }

      // Date Filter
      if (_selectedStartDate != null || _selectedEndDate != null) {
        DateTime? txnDate;
        if (data['transactionDate'] is Timestamp) {
          txnDate = (data['transactionDate'] as Timestamp).toDate();
        } else if (data['transactionDate'] is String) {
          txnDate = DateTime.tryParse(data['transactionDate']);
        }
        
        if (txnDate != null) {
          if (_selectedStartDate != null && txnDate.isBefore(_selectedStartDate!)) {
            return false;
          }
          // add 1 day to end date to include the whole day
          if (_selectedEndDate != null && txnDate.isAfter(_selectedEndDate!.add(const Duration(days: 1)))) {
            return false;
          }
        }
      }
      
      return true;
    }).toList();
  }

  Future<Map<String, dynamic>> _fetchCustomerDetails(Map<String, dynamic> data) async {
    String cType = 'Registered Customer';
    String cName = data['customerName'] ?? '';
    String cEmail = data['customerEmail'] ?? '';
    String cPhone = '';
    
    String userId = data['userId'] ?? data['customerId'] ?? '';
    if (userId.isNotEmpty) {
      try {
        final uSnap = await _db.collection('users').doc(userId).get();
        if (uSnap.exists) {
          final uData = uSnap.data() as Map<String, dynamic>;
          cName = uData['name'] ?? uData['fullName'] ?? cName;
          cEmail = uData['email'] ?? cEmail;
          cPhone = uData['phone'] ?? uData['phoneNumber'] ?? '';
          return {'name': cName, 'email': cEmail, 'phone': cPhone, 'type': cType};
        }
      } catch (_) {}
    }
    
    cType = 'Walk-in Customer';
    
    String bookingId = data['bookingId'] ?? '';
    if (bookingId.isNotEmpty) {
      try {
        final bQuery = await _db.collection('bookings').where(FieldPath.documentId, isEqualTo: bookingId).limit(1).get();
        if (bQuery.docs.isNotEmpty) {
          final bData = bQuery.docs.first.data();
          
          bool isWalkIn = bData['isWalkIn'] ?? false;
          if (!isWalkIn) {
            cType = 'Registered Customer';
          }
          
          if (cName.isEmpty || cName.toLowerCase() == 'customer' || cName == userId) {
            cName = bData['customerName'] ?? cName;
          }
          if (cEmail.isEmpty) {
            cEmail = bData['customerEmail'] ?? '';
          }
          if (cPhone.isEmpty) {
            cPhone = bData['customerPhone'] ?? '';
          }
          
          // Deep dive: Try fetching User from Booking's customerId
          String bUserId = bData['customerId'] ?? bData['userId'] ?? '';
          if (bUserId.isNotEmpty) {
            final uSnap2 = await _db.collection('users').doc(bUserId).get();
            if (uSnap2.exists) {
              final uData2 = uSnap2.data() as Map<String, dynamic>;
              cName = uData2['name'] ?? uData2['fullName'] ?? cName;
              cEmail = uData2['email'] ?? cEmail;
              cPhone = uData2['phone'] ?? uData2['phoneNumber'] ?? '';
              return {'name': cName, 'email': cEmail, 'phone': cPhone, 'type': 'Registered Customer'};
            }
          }
        }
      } catch (_) {}
    }
    
    if (cName == userId || cName.isEmpty || cName.toLowerCase() == 'customer' || cName.toLowerCase() == 'unknown name') {
      cName = cEmail.isNotEmpty ? cEmail : 'Unknown Name';
    }
    
    if (cName == cEmail) {
      cEmail = '';
    }
    
    return {'name': cName, 'email': cEmail, 'phone': cPhone, 'type': cType};
  }

  @override
  void initState() {
    super.initState();
    _fetchAdminData();
  }

  Future<void> _fetchAdminData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final centerId = doc.data()?['centerId'];
        setState(() {
          _adminCenterId = centerId;
          _userAvatarUrl = doc.data()?['photoUrl'];
        });
        if (centerId != null) {
          final centerDoc = await _db.collection('car_wash_centers').doc(centerId).get();
          if (centerDoc.exists && mounted) {
            setState(() {
              _currency = centerDoc.data()?['baseCurrency'] ?? "\$";
            });
          }
        }
      }
    }
  }

  Future<void> _exportCSV() async {
    final query = await _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).get();
    final filteredDocs = _filterTransactions(query.docs);
    String csv = "Transaction ID,Customer Name,Amount,Method,Date,Status\n";
    for (var doc in filteredDocs) {
      final data = doc.data() as Map<String, dynamic>;
      String dateStr = data['transactionDate']?.toString() ?? 'N/A';
      csv += "${doc.id},${data['customerName'] ?? 'Walk-in Customer'},${data['amount'] ?? 0.0},${data['paymentMethod'] ?? 'unknown'},$dateStr,${data['paymentStatus'] ?? 'pending'}\n";
    }
    
    if (mounted) {
      downloadFile(csv, 'transactions_export_${DateTime.now().millisecondsSinceEpoch}.csv');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("CSV downloaded successfully."),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
    }
  }

  Future<void> _exportPDF() async {
    final query = await _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).get();
    final filteredDocs = _filterTransactions(query.docs);
    double gross = 0;
    
    filteredDocs.sort((a, b) {
      final dateA = (a.data() as Map<String, dynamic>)['transactionDate']?.toString() ?? '';
      final dateB = (b.data() as Map<String, dynamic>)['transactionDate']?.toString() ?? '';
      return dateB.compareTo(dateA);
    });

    List<List<String>> tableData = [
      ["ID", "Customer", "Amount", "Method", "Date", "Status"]
    ];

    for (var doc in filteredDocs) {
      final data = doc.data() as Map<String, dynamic>;
      final status = data['paymentStatus'] ?? 'pending';
      final method = data['paymentMethod'] ?? 'unknown';
      final amount = (data['amount'] ?? 0.0).toDouble();
      
      if (status == 'completed' || status == 'paid') {
        gross += amount;
      }

      String dateStr = "Unknown";
      if (data['transactionDate'] != null) {
        if (data['transactionDate'] is Timestamp) {
          final dt = (data['transactionDate'] as Timestamp).toDate();
          dateStr = "${dt.year}-${dt.month.toString().padLeft(2,'0')}-${dt.day.toString().padLeft(2,'0')} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}";
        } else {
          dateStr = data['transactionDate'].toString();
        }
      }

      tableData.add([
        doc.id.substring(0, 8),
        (data['customerName'] ?? data['userId'] ?? 'Walk-in').toString(),
        "$_currency${amount.toStringAsFixed(2)}",
        method.toString().toUpperCase(),
        dateStr,
        status.toString().toUpperCase(),
      ]);
    }
    
    double tax = gross * 0.125;
    double net = gross - tax;
    
    final pdf = pw.Document();
    
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Text("SMART CAR WASH - FINANCIAL REPORT", style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
            ),
            pw.SizedBox(height: 20),
            pw.Text("Center ID: $_adminCenterId"),
            pw.Text("Date Generated: ${DateTime.now().toString()}"),
            if (_selectedMethodFilter != 'All' || _selectedStartDate != null) 
              pw.Text("Filters Applied: Method=$_selectedMethodFilter | Dates: ${_selectedStartDate?.toString().split(' ')[0] ?? '*'} - ${_selectedEndDate?.toString().split(' ')[0] ?? '*'}"),
            pw.SizedBox(height: 30),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text("GROSS REVENUE: $_currency${gross.toStringAsFixed(2)}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 10),
                  pw.Text("TAX LIABILITY (12.5%): $_currency${tax.toStringAsFixed(2)}"),
                  pw.SizedBox(height: 10),
                  pw.Text("NET DISBURSED: $_currency${net.toStringAsFixed(2)}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.green)),
                ]
              )
            ),
            pw.SizedBox(height: 30),
            pw.Text("TRANSACTION LEDGER (${filteredDocs.length} RECORDS)", style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headers: tableData[0],
              data: tableData.sublist(1),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
              cellHeight: 25,
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.center,
                4: pw.Alignment.center,
                5: pw.Alignment.center,
              },
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();

    if (mounted) {
      downloadBytes(bytes, 'financial_report_${DateTime.now().millisecondsSinceEpoch}.pdf');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("PDF Report generated successfully."),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/financial',
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: _adminCenterId == null 
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 24),
                      _buildFilters(),
                      const SizedBox(height: 24),
                      _buildTaxSummaryCardsStream(),
                      const SizedBox(height: 28),
                      _buildTransactionsSection(),
                    ],
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 56,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          const Expanded(child: SizedBox()),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 14, 
                backgroundColor: const Color(0xFF0F172A), 
                backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty ? NetworkImage(_userAvatarUrl!) : null,
                child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 16) : null,
              ),
              const SizedBox(width: 8),
              const Text("Admin User", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Financial & Payout Ledger",
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            SizedBox(height: 6),
            Text(
              "Review real-time details from the TRANSACTIONS collection in Cloud Firestore.",
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: _exportPDF,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: const Text("DOWNLOAD PDF", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: _exportCSV,
              icon: const Icon(Icons.table_chart_outlined, size: 16),
              label: const Text("EXPORT CSV", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Text("Filter by:", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(width: 16),
          // Search Field
          Expanded(
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFCBD5E1)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
                decoration: const InputDecoration(
                  hintText: "Search ID, Name, or Email...",
                  hintStyle: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                  prefixIcon: Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
                style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Method Dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFCBD5E1)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedMethodFilter,
                icon: const Icon(Icons.keyboard_arrow_down, size: 16),
                style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                onChanged: (String? newValue) {
                  setState(() {
                    _selectedMethodFilter = newValue!;
                  });
                },
                items: <String>['All', 'Cash', 'Card (In-Store)', 'Card (Online)', 'QR Code', 'Online Payment', 'PayPal']
                    .map<DropdownMenuItem<String>>((String value) {
                  return DropdownMenuItem<String>(
                    value: value,
                    child: Text(value.toUpperCase()),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Date Picker
          OutlinedButton.icon(
            onPressed: () async {
              final DateTimeRange? picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
                initialDateRange: _selectedStartDate != null && _selectedEndDate != null
                    ? DateTimeRange(start: _selectedStartDate!, end: _selectedEndDate!)
                    : null,
                builder: (context, child) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400, maxHeight: 500),
                      child: child,
                    ),
                  );
                },
              );
              if (picked != null) {
                setState(() {
                  _selectedStartDate = picked.start;
                  _selectedEndDate = picked.end;
                });
              }
            },
            icon: const Icon(Icons.calendar_today, size: 14, color: Color(0xFF64748B)),
            label: Text(
              _selectedStartDate == null 
                ? "Select Date Range" 
                : "${_selectedStartDate!.year}-${_selectedStartDate!.month}-${_selectedStartDate!.day} to ${_selectedEndDate!.year}-${_selectedEndDate!.month}-${_selectedEndDate!.day}",
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
          ),
          if (_selectedStartDate != null || _selectedMethodFilter != 'All' || _searchQuery.isNotEmpty) ...[
            const SizedBox(width: 16),
            TextButton(
              onPressed: () {
                setState(() {
                  _selectedStartDate = null;
                  _selectedEndDate = null;
                  _selectedMethodFilter = 'All';
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
              child: const Text("Clear Filters", style: TextStyle(fontSize: 13, color: Color(0xFFDC2626))),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildTaxSummaryCardsStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).snapshots(),
      builder: (context, snapshot) {
        double grossRevenue = 0.0;
        double taxLiability = 0.0;
        double netDisbursed = 0.0;

        if (snapshot.hasData) {
          final filteredDocs = _filterTransactions(snapshot.data!.docs);
          for (var doc in filteredDocs) {
            final data = doc.data() as Map<String, dynamic>;
            final double amount = (data['amount'] ?? 0.0).toDouble();
            final String status = data['paymentStatus'] ?? 'pending';
            
            if (status == 'paid' || status == 'completed') {
              grossRevenue += amount;
            }
          }
          // Assuming 12.5% VAT
          taxLiability = grossRevenue * 0.125;
          netDisbursed = grossRevenue - taxLiability;
        }

        return Row(
          children: [
            Expanded(
              child: _buildSummaryCard(
                title: "GROSS REVENUE (TRANSACTIONS)",
                value: "$_currency${grossRevenue.toStringAsFixed(2)} MTD",
                subtitle: "Gross billing sums",
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildSummaryCard(
                title: "TAX LIABILITY (12.5% VAT)",
                value: "$_currency${taxLiability.toStringAsFixed(2)} MTD",
                subtitle: "VAT Collections",
                color: const Color(0xFFD97706),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildSummaryCard(
                title: "NET DISBURSED",
                value: "$_currency${netDisbursed.toStringAsFixed(2)} MTD",
                subtitle: "Settled ledger payouts",
                color: const Color(0xFF16A34A),
              ),
            ),
          ],
        );
      }
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required String subtitle,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.8),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
        ],
      ),
    );
  }

  Widget _buildTransactionsSection() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: const Row(
              children: [
                Expanded(flex: 2, child: _TableHeader("TRANSACTION ID & REF")),
                Expanded(flex: 2, child: _TableHeader("BOOKING ID")),
                Expanded(flex: 2, child: _TableHeader("CUSTOMER")),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: _TableHeader("AMOUNT"))),
                Expanded(flex: 1, child: Align(alignment: Alignment.center, child: _TableHeader("METHOD"))),
                Expanded(flex: 2, child: _TableHeader("TXN DATE")),
                Expanded(flex: 1, child: Align(alignment: Alignment.center, child: _TableHeader("STATUS"))),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Padding(padding: const EdgeInsets.all(24), child: Text("Error: ${snapshot.error}"));
              if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
              
              var docs = snapshot.data!.docs;
              docs = _filterTransactions(docs);
              
              if (docs.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text("No transactions found matching your filters.", style: TextStyle(color: Color(0xFF64748B))),
                  ),
                );
              }

              // Sort in memory to avoid needing a composite index
              docs.sort((a, b) {
                final dataA = a.data() as Map<String, dynamic>;
                final dataB = b.data() as Map<String, dynamic>;
                final dateA = dataA['transactionDate'] ?? '';
                final dateB = dataB['transactionDate'] ?? '';
                return dateB.toString().compareTo(dateA.toString());
              });

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final txnId = docs[index].id;
                  
                  final String status = data["paymentStatus"] ?? 'pending';
                  final String method = data["paymentMethod"] ?? 'unknown';

                  Color statusBg, statusFg;
                  if (status == "paid") {
                    statusBg = const Color(0xFFDCFCE7);
                    statusFg = const Color(0xFF166534);
                  } else if (status == "pending") {
                    statusBg = const Color(0xFFFEF9C3);
                    statusFg = const Color(0xFF854D0E);
                  } else if (status == "refunded") {
                    statusBg = const Color(0xFFE0F2FE);
                    statusFg = const Color(0xFF0369A1);
                  } else {
                    statusBg = const Color(0xFFFEE2E2);
                    statusFg = const Color(0xFF991B1B);
                  }

                  Color methodColor;
                  if (method == "cash") {
                    methodColor = const Color(0xFF475569);
                  } else if (method == "online_payment") {
                    methodColor = const Color(0xFF0284C7);
                  } else if (method == "paypal") {
                    methodColor = const Color(0xFF0E7490);
                  } else {
                    methodColor = const Color(0xFF6D28D9);
                  }
                  
                  String formattedDate = "Unknown";
                  if (data['transactionDate'] != null) {
                    DateTime? date;
                    if (data['transactionDate'] is Timestamp) {
                      date = (data['transactionDate'] as Timestamp).toDate();
                    } else if (data['transactionDate'] is String) {
                      date = DateTime.tryParse(data['transactionDate']);
                    }
                    if (date != null) {
                      formattedDate = "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
                    }
                  }

                  
                  String userId = data['userId'] ?? data['customerId'] ?? '';

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                txnId.substring(0, 8),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), fontFamily: 'monospace'),
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                data["paymentReference"] ?? 'No ref',
                                style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontFamily: 'monospace'),
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            (data['bookingId'] ?? 'N/A').toString().toUpperCase().length > 8 
                                ? (data['bookingId'] ?? 'N/A').toString().toUpperCase().substring(0, 8) 
                                : (data['bookingId'] ?? 'N/A').toString().toUpperCase(),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), fontFamily: 'monospace'),
                            maxLines: 1,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: FutureBuilder<Map<String, dynamic>>(
                                  future: _fetchCustomerDetails(data),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.waiting) {
                                      return const Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text("Loading...", style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                                        ]
                                      );
                                    }

                                    final details = snapshot.data ?? {'name': 'Unknown Name', 'email': '', 'phone': '', 'type': 'Walk-in Customer'};
                                    String cType = details['type'];
                                    String cName = details['name'];
                                    String cEmail = details['email'];
                                    String cPhone = details['phone'];

                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(cType, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: cType == 'Registered Customer' ? const Color(0xFF10B981) : const Color(0xFF38BDF8)), maxLines: 1),
                                        const SizedBox(height: 2),
                                        Text(cName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        if (cEmail.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(cEmail, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ],
                                        if (cPhone.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(cPhone, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ],
                                      ],
                                    );
                                  },
                                ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              "$_currency${(data['amount'] ?? 0.0).toDouble().toStringAsFixed(2)}",
                              style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Align(
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: methodColor.withOpacity(0.1), borderRadius: BorderRadius.circular(4)),
                              child: Text(
                                method,
                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: methodColor),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(formattedDate, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        ),
                        Expanded(
                          flex: 1,
                          child: Align(
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(12)),
                              child: Text(
                                status,
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusFg),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }
          ),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final String text;
  const _TableHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8),
    );
  }
}
