package ru.godnocode.petropavlovsk

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Бой считается 60 шагами в секунду без сглаживания между ними: на экранах 90/120 Гц кадры
        // шли бы неровно (то один шаг, то два), а бюджет кадра меньше. Просим 60 Гц для всего приложения, пока оно на экране.
        val attrs = window.attributes
        attrs.preferredRefreshRate = 60f
        window.attributes = attrs
    }
}
