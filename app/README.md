# Travel Planner - app

Client Flutter per web e Android.

```bash
flutter run -d chrome                                            # API su http://localhost:5147
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5147
flutter test                                                     # test di comportamento + golden
flutter test --update-goldens test/goldens_test.dart             # rigenera i riferimenti grafici
```

I riferimenti grafici (desktop 1440x900, mobile 390x844) sono in `test/goldens/`.

## Design

Tema cartografico: inchiostro `#12343B`, carta `#EEF2EF`, curve di livello `#B9CBC4`,
sentiero `#F2B134`, acqua `#2F7F8A`. Font unico Overpass (OFL, in `assets/fonts/`).
