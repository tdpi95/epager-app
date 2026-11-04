package com.tdpi.epager.epager_app

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

class EpagerApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        ensureEngine()
    }

    fun ensureEngine(): FlutterEngine {
        FlutterEngineCache.getInstance().get(ENGINE_ID)?.let { return it }
        val engine = FlutterEngine(this)
        AndroidNotificationBridge.attach(this, engine.dartExecutor.binaryMessenger)
        AppIconBridge.attach(this, engine.dartExecutor.binaryMessenger)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
        return engine
    }

    companion object {
        const val ENGINE_ID = "epager_engine"
    }
}
