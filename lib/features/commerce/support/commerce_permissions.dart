import 'package:abc_app/features/auth/services/auth_service.dart';

bool get canPurchaseFinance => AuthService.hasPermission('finance.read');
bool get canPurchaseRead =>
    AuthService.hasPermission('inventory.read') &&
    (canPurchaseFinance || AuthService.hasPermission('inventory.receive'));
bool get canPurchaseWrite =>
    canPurchaseRead && AuthService.hasPermission('inventory.receive');
bool get canSaleWrite =>
    AuthService.hasPermission('orders.read') &&
    AuthService.hasPermission('orders.create');
