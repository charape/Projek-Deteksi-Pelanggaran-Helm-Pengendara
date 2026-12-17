package id.cekhelm.mobile

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val oauthChannel = "id.cekhelm.mobile/oauth"
    private var pendingOAuthResult: MethodChannel.Result? = null
    private var awaitingBrowserReturn: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, oauthChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startGoogleBrowserOAuth" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_URL", "URL OAuth kosong.", null)
                            return@setMethodCallHandler
                        }
                        pendingOAuthResult?.success(null)
                        pendingOAuthResult = result
                        awaitingBrowserReturn = true
                        try {
                            val parsed = Uri.parse(url)
                            try {
                                val colorParams = CustomTabColorSchemeParams.Builder()
                                    .setToolbarColor(Color.parseColor("#0F295C"))
                                    .build()
                                val customTabsIntent = CustomTabsIntent.Builder()
                                    .setDefaultColorSchemeParams(colorParams)
                                    .setShowTitle(true)
                                    .build()
                                customTabsIntent.intent.addFlags(Intent.FLAG_ACTIVITY_NO_HISTORY)
                                customTabsIntent.launchUrl(this, parsed)
                            } catch (_: Exception) {
                                val intent = Intent(Intent.ACTION_VIEW, parsed).apply {
                                    addCategory(Intent.CATEGORY_BROWSABLE)
                                    addFlags(Intent.FLAG_ACTIVITY_NO_HISTORY)
                                }
                                startActivity(intent)
                            }
                        } catch (e: Exception) {
                            awaitingBrowserReturn = false
                            pendingOAuthResult = null
                            result.error("LAUNCH_FAILED", e.message, null)
                        }
                    }
                    "getSigningSha1" -> {
                        result.success(readSigningSha1())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleDeepLink(intent.data)
    }

    override fun onResume() {
        super.onResume()
        handleDeepLink(intent?.data)
        if (awaitingBrowserReturn && pendingOAuthResult != null) {
            Handler(Looper.getMainLooper()).postDelayed({
                if (awaitingBrowserReturn && pendingOAuthResult != null) {
                    awaitingBrowserReturn = false
                    val pending = pendingOAuthResult
                    pendingOAuthResult = null
                    pending?.success(null)
                }
            }, 450)
        }
    }

    private fun handleDeepLink(uri: Uri?) {
        if (uri == null) return
        if (uri.scheme == "cekhelm" && uri.host == "auth") {
            awaitingBrowserReturn = false
            val pending = pendingOAuthResult
            if (pending != null) {
                pendingOAuthResult = null
                pending.success(uri.toString())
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
