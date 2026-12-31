import 'package:finfamily/models/transaction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('usulan pos anggaran dari nama barang', () {
    expect(suggestPos('Bayar internet', Kategori.sekunder), PosAnggaran.tagihan);
    expect(suggestPos('Cicilan motor', Kategori.sekunder), PosAnggaran.cicilan);
    expect(suggestPos('Beras', Kategori.primer), PosAnggaran.kebutuhan);
    expect(suggestPos('Kopi', Kategori.sekunder), PosAnggaran.bebas);
  });
}
