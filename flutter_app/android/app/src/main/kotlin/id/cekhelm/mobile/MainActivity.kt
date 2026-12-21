package id.cekhelm.mobile

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val oauthChannel = "id.cekhelm.mobile/oauth"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, oauthChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSigningSha1" -> result.success(readSigningSha1())
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun readSigningSha1(): String {
        return try {
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES
                )
                val signingInfo = info.signingInfo
                if (signingInfo == null) emptyArray()
                else if (signingInfo.hasMultipleSigners()) signingInfo.apkContentsSigners
                else signingInfo.signingCertificateHistory
            } else {
                val info = packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNATURES
                )
                info.signatures ?: emptyArray()
            }
            if (signatures.isEmpty()) return ""
            val md = MessageDigest.getInstance("SHA1")
            val digest = md.digest(signatures[0].toByteArray())
            digest.joinToString(":") { b -> "%02X".format(b) }
        } catch (_: Exception) {
            ""
        }
    }
}
