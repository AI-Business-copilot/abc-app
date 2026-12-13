class SupplierItem {
  final String id;
  final String code;
  final String name;
  final String phone;
  final String contactPerson;
  final String email;
  final String address;
  final String taxCode;
  final String note;
  final String debtAmount;
  final bool isActive;
  final String paymentTerms;
  final int? paymentDueDays;

  const SupplierItem({
    required this.id,
    required this.code,
    required this.name,
    required this.phone,
    required this.contactPerson,
    required this.email,
    required this.address,
    required this.taxCode,
    required this.note,
    required this.debtAmount,
    required this.isActive,
    this.paymentTerms = '',
    this.paymentDueDays,
  });

  factory SupplierItem.fromJson(Map<String, dynamic> json) {
    return SupplierItem(
      id: json['id']?.toString() ?? '',
      code: json['supplierCode']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      contactPerson: json['contactPerson']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      taxCode: json['taxCode']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      debtAmount: json['debtAmount']?.toString() ?? '0.00',
      isActive: json['isActive'] as bool? ?? true,
      paymentTerms: json['paymentTerms']?.toString() ?? '',
      paymentDueDays: (json['paymentDueDays'] as num?)?.toInt(),
    );
  }
}

class SupplierPage {
  final List<SupplierItem> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const SupplierPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  bool get hasMore => page < totalPages;

  factory SupplierPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return SupplierPage(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => SupplierItem.fromJson(e))
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 20,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}
