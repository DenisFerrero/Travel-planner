# Il plugin del riconoscimento del testo cita anche i modelli cinese, devanagari, giapponese e coreano, che non
# includiamo (gli scontrini si leggono con l'alfabeto latino): R8 non deve cercarli.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
