enum PromoType {
  persen('persen', 'Persen (%)'),
  nominal('nominal', 'Potongan (Rp)');

  const PromoType(this.value, this.label);
  final String value;
  final String label;

  static PromoType fromValue(String? raw) {
    return PromoType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PromoType.persen,
    );
  }
}

enum UserRole {
  customer('customer', 'Customer'),
  barista('barista', 'Barista'),
  manager('manager', 'Manager'),
  admin('admin', 'Admin');

  const UserRole(this.value, this.label);
  final String value;
  final String label;

  bool get isStaff => this != UserRole.customer;
  bool get canOperatePos =>
      this == UserRole.barista ||
      this == UserRole.manager ||
      this == UserRole.admin;
  bool get canOperateBarista =>
      this == UserRole.barista ||
      this == UserRole.manager ||
      this == UserRole.admin;
  bool get canManageCatalogAndStock =>
      this == UserRole.manager || this == UserRole.admin;
  bool get canViewReports =>
      this == UserRole.manager || this == UserRole.admin;
  bool get canViewAndRegisterStaff =>
      this == UserRole.manager || this == UserRole.admin;
  bool get canManageCafeSettings =>
      this == UserRole.manager || this == UserRole.admin;
  bool get canManageStaffAndSettings => this == UserRole.admin;

  static UserRole fromValue(String? raw) {
    if (raw == 'kasir') return UserRole.barista;
    return UserRole.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => UserRole.customer,
    );
  }
}

enum OrderType {
  appAndroid('app_android', 'Aplikasi Android'),
  posWeb('pos_web', 'Kasir POS');

  const OrderType(this.value, this.label);
  final String value;
  final String label;

  static OrderType fromValue(String? raw) {
    return OrderType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => OrderType.posWeb,
    );
  }
}

enum ServiceType {
  dineIn('dine_in', 'Dine-In'),
  takeaway('takeaway', 'Takeaway');

  const ServiceType(this.value, this.label);
  final String value;
  final String label;

  static ServiceType fromValue(String? raw) {
    return ServiceType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ServiceType.dineIn,
    );
  }
}

enum PaymentMethod {
  tunai('tunai', 'Tunai (Cash)'),
  qris('qris', 'QRIS Dinamis'),
  debit('debit', 'Transfer Bank / Debit'),
  kredit('kredit', 'Kredit / EDC');

  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

  static PaymentMethod fromValue(String? raw) {
    return PaymentMethod.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PaymentMethod.tunai,
    );
  }
}

enum PaymentStatus {
  belumBayar('belum_bayar', 'Menunggu Pembayaran'),
  lunas('lunas', 'Lunas'),
  voided('void', 'Void / Batal');

  const PaymentStatus(this.value, this.label);
  final String value;
  final String label;

  static PaymentStatus fromValue(String? raw) {
    return PaymentStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PaymentStatus.belumBayar,
    );
  }
}

enum OrderStatus {
  menunggu('menunggu', 'Menunggu'),
  diproses('diproses', 'Diproses'),
  selesai('selesai', 'Siap Diambil');

  const OrderStatus(this.value, this.label);
  final String value;
  final String label;

  static OrderStatus fromValue(String? raw) {
    return OrderStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => OrderStatus.menunggu,
    );
  }
}

enum ShiftStatus {
  open('open', 'Aktif / Buka'),
  closed('closed', 'Tutup Shift');

  const ShiftStatus(this.value, this.label);
  final String value;
  final String label;

  static ShiftStatus fromValue(String? raw) {
    return ShiftStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ShiftStatus.open,
    );
  }
}
