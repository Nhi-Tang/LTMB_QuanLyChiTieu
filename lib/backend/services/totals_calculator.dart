import '../models/transaction_model.dart';

class TotalsCalculator {
  static double calculateTotalIncome(List<TransactionItem> transactions) {
    double sum = 0.0;
    for (var t in transactions) {
      if (!t.isDeleted && !t.isExpense) sum += t.amount;
    }
    return sum;
  }

  static double calculateTotalExpense(List<TransactionItem> transactions) {
    double sum = 0.0;
    for (var t in transactions) {
      if (!t.isDeleted && t.isExpense) sum += t.amount;
    }
    return sum;
  }

  static double calculateBalance(List<TransactionItem> transactions) {
    double sum = 0.0;
    for (var t in transactions) {
      if (t.isDeleted) continue;
      sum += t.isExpense ? -t.amount : t.amount;
    }
    return sum;
  }
}
