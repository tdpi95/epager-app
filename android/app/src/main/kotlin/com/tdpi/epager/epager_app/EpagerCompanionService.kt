package com.tdpi.epager.epager_app

import android.companion.AssociationInfo
import android.companion.CompanionDeviceService
import android.content.Intent
import androidx.core.content.ContextCompat

class EpagerCompanionService : CompanionDeviceService() {
    @Suppress("OVERRIDE_DEPRECATION")
    override fun onDeviceAppeared(associationInfo: AssociationInfo) {
        if (EpagerConnectionService.isEnabled(this)) {
            ContextCompat.startForegroundService(
                this,
                Intent(this, EpagerConnectionService::class.java),
            )
        }
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onDeviceDisappeared(associationInfo: AssociationInfo) {
        // BoardController owns reconnect/backoff. Presence short-circuits the next start when seen.
    }
}
