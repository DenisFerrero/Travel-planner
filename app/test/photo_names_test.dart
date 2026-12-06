import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/features/trips/data/photo_models.dart';

void main() {
  test('il nome dato dal selettore di Android diventa come quello della fotocamera', () {
    final taken = DateTime(2027, 3, 5, 11, 15, 0);

    expect(TripPhotos.pickedName('1000000021.mp4', taken), 'VID_20270305_111500.mp4');
    expect(TripPhotos.pickedName('1000000022.jpg', taken), 'IMG_20270305_111500.jpg');
    expect(TripPhotos.pickedName('1000000023', taken), 'IMG_20270305_111500');
    // I nomi veri restano; senza data dello scatto resta l'identificativo.
    expect(TripPhotos.pickedName('Colosseo al tramonto.jpg', taken), 'Colosseo al tramonto.jpg');
    expect(TripPhotos.pickedName('PXL_20270305_101500123.mp4', taken), 'PXL_20270305_101500123.mp4');
    expect(TripPhotos.pickedName('1000000021.mp4', null), '1000000021.mp4');
  });
}
