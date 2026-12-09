class CustomerItem {
  final String id;
  final String name;
  final String phone;
  final String createdAt;
  final String code;
  final String address;
  final String note;
  final String avatarUrl;

  const CustomerItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.createdAt,
    this.code = '',
    this.address = '',
    this.note = '',
    this.avatarUrl = '',
  });

  factory CustomerItem.fromJson(Map<String, dynamic> json) {
    return CustomerItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString() ?? '',
    );
  }

  CustomerItem withProfile(CustomerItem profile) => CustomerItem(
        id: id,
        name: profile.name.trim().isEmpty ? name : profile.name,
        phone: profile.phone.trim().isEmpty ? phone : profile.phone,
        createdAt: createdAt,
        code: profile.code,
        address: profile.address,
        note: profile.note,
        avatarUrl: profile.avatarUrl,
      );
}

class CustomerPage {
  final List<CustomerItem> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const CustomerPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  bool get hasMore => page < totalPages;

  factory CustomerPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CustomerPage(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => CustomerItem.fromJson(e))
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 20,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}
