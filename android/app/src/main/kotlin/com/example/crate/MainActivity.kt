package com.example.crate
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.speech.tts.TextToSpeech
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : AudioServiceActivity() {
 private var voice: TextToSpeech?=null
 override fun onDestroy(){
    voice?.shutdown()
    super.onDestroy()
 }
 override fun configureFlutterEngine(engine: FlutterEngine) {
  super.configureFlutterEngine(engine)
  MethodChannel(engine.dartExecutor.binaryMessenger,"aura/host").setMethodCallHandler { call,result ->
   val text=call.arguments as? String
   if(call.method!="announce"||text==null){ result.notImplemented() }
   else {
     fun speakLocal(){
       val local=voice?.voices?.firstOrNull { !it.isNetworkConnectionRequired && it.locale.language==java.util.Locale.getDefault().language }
       if(local==null){result.error("voice","No local voice",null);return}
       voice?.voice=local
       voice?.speak(text,TextToSpeech.QUEUE_FLUSH,null,"aura")
       result.success(null)
     }
     if(voice==null){
       voice=TextToSpeech(this) { code -> if(code==TextToSpeech.SUCCESS) speakLocal() else result.error("voice","Voice unavailable",null) }
     }else speakLocal()
   }
  }
  MethodChannel(engine.dartExecutor.binaryMessenger, "aura/widget").setMethodCallHandler { call, result ->
    when (call.method) {
      "update" -> {
        NowPlayingWidget.update(applicationContext, call.argument<String>("title"),
          call.argument<String>("artist"), call.argument<Boolean>("playing") == true)
        result.success(null)
      }
      "clear" -> {
        NowPlayingWidget.update(applicationContext, null, null, false)
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }
  MethodChannel(engine.dartExecutor.binaryMessenger, "aura/vault").setMethodCallHandler { call, result ->
   try {
    val alias="aura.credentials.v1"
    val store=KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    val key=store.getKey(alias,null) as? SecretKey ?: KeyGenerator.getInstance("AES","AndroidKeyStore").run {
     init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
       .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
     generateKey()
    }
    val bytes=call.arguments as ByteArray
    val c=Cipher.getInstance("AES/GCM/NoPadding")
    when(call.method){
     "seal" -> { c.init(Cipher.ENCRYPT_MODE,key); result.success(c.iv+c.doFinal(bytes)) }
     "open" -> { c.init(Cipher.DECRYPT_MODE,key,GCMParameterSpec(128,bytes,0,12)); result.success(c.doFinal(bytes,12,bytes.size-12)) }
     else -> result.notImplemented()
    }
   }catch(e:Exception){result.error("vault","Device encryption failed",null)}
  }
 }
}
