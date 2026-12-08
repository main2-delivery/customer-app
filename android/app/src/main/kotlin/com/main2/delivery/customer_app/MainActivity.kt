package com.main2.delivery.customer_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 주문 알림 채널 (중요도 높음 → 화면 위 팝업·잠금 화면 표시, DUDU-93)
        // 안드로이드 8 이상은 채널이 있어야 하고, 한 번 만든 채널의 중요도는 앱에서 못 바꿈
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "ddip_order",
                "주문 알림",
                NotificationManager.IMPORTANCE_HIGH
            )
            channel.description = "주문 접수·조리 완료·배달 상태 알림"
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
