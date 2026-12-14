# Reglas por si algún día se vuelve a activar R8 (isMinifyEnabled = true).
#
# youtubedl-android usa reflexión para descomprimir Python con Apache Commons
# Compress y para leer las respuestas JSON de GitHub con Jackson. Sin estas
# reglas, R8 renombra/fusiona esas clases y el motor falla con errores como
# "class b2 is not a concrete class" durante YoutubeDL.init().

-keep class com.yausername.** { *; }
-keep class org.apache.commons.compress.** { *; }
-keep class org.apache.commons.io.** { *; }
-keep class com.fasterxml.jackson.** { *; }

-dontwarn com.fasterxml.jackson.**
-dontwarn org.apache.commons.compress.**
-dontwarn org.apache.commons.io.**
