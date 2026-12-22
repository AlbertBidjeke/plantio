package br.pessoal.plantio

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.time.ZonedDateTime
import java.util.Locale
import org.json.JSONObject

/**
 * Lembrete mensal do aporte: uma notificação no dia escolhido, às 9h. Tocar nela abre a tela de registrar.
 * Funciona sem servidor: o Android guarda o alarme e o refaz depois de reiniciar o celular.
 * No mês em que a pessoa já aplicou, o lembrete fica quieto.
 * Se o plano tem data, ele diz quanto guardar no mês; com o valor, não aparece na tela bloqueada.
 */
object Reminder {
    const val ACTION = "br.pessoal.plantio.LEMBRETE_APORTE"
    const val EXTRA_OPEN = "abrir_aporte"
    private const val CHANNEL = "lembrete_aporte"
    private val months = listOf("janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro")

    /** O app foi aberto pela notificação e ainda não mostrou a tela de registrar. */
    @Volatile var pendingOpen = false

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("lembrete", Context.MODE_PRIVATE)
    fun enabled(ctx: Context) = prefs(ctx).getBoolean("on", false)
    fun day(ctx: Context) = prefs(ctx).getInt("day", 5)
    fun asked(ctx: Context) = prefs(ctx).getBoolean("asked", false)
    fun markAsked(ctx: Context) = prefs(ctx).edit().putBoolean("asked", true).apply()

    /** Último mês (AAAA-MM) com aplicação: nesse mês o lembrete fica quieto. */
    fun setDone(ctx: Context, month: String?) = prefs(ctx).edit().putString("feito", month).apply()
    fun doneThisMonth(ctx: Context) = prefs(ctx).getString("feito", null) == thisMonth()

    // sem o idioma do celular: em alguns, os números sairiam com outros algarismos
    private fun thisMonth() = ZonedDateTime.now().let { "%04d-%02d".format(Locale.ROOT, it.year, it.monthValue) }

    /** Quanto o plano pede em cada mês (AAAA-MM: "R$ 1.200"), calculado pelo app. Vazio apaga os valores antigos. */
    fun setAmounts(ctx: Context, amounts: Map<String, Any?>) {
        val o = JSONObject()
        for ((month, v) in amounts) if (v is String && v.isNotBlank()) o.put(month, v.take(30))
        prefs(ctx).edit().putString("valores", o.toString()).apply()
    }

    private fun amountNow(ctx: Context): String? = try {
        JSONObject(prefs(ctx).getString("valores", null) ?: "{}").optString(thisMonth()).ifBlank { null }
    } catch (_: Exception) {
        null
    }

    fun set(ctx: Context, on: Boolean, day: Int) {
        prefs(ctx).edit().putBoolean("on", on).putInt("day", if (day in 1..28) day else 5).apply()
        if (on) schedule(ctx) else cancel(ctx)
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 1, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(ctx: Context) {
        val now = ZonedDateTime.now()
        var t = now.withDayOfMonth(day(ctx)).withHour(9).withMinute(0).withSecond(0).withNano(0)
        if (!t.isAfter(now)) t = t.plusMonths(1)
        ctx.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.toInstant().toEpochMilli(), pending(ctx))
    }

    private fun cancel(ctx: Context) = ctx.getSystemService(AlarmManager::class.java).cancel(pending(ctx))

    fun post(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Lembrete do aporte", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Uma vez por mês, no dia do aporte"
        })
        val month = months[ZonedDateTime.now().monthValue - 1]
        val open = PendingIntent.getActivity(
            ctx, 2,
            Intent(ctx, MainActivity::class.java)
                .putExtra(EXTRA_OPEN, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val amount = amountNow(ctx)
        val text = if (amount == null) "Toque para confirmar o que você aplicou."
        else "Seu plano pede $amount neste mês. Toque para registrar o que você aplicar."
        val b = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_plantio)
            .setColor(0xFF0F2340.toInt())
            .setContentTitle("Hora de plantar: aporte de $month")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setAutoCancel(true)
        if (amount != null) b.setVisibility(Notification.VISIBILITY_SECRET) // tem valor: nada na tela bloqueada
        nm.notify(11, b.build())
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Reminder.ACTION -> if (Reminder.enabled(ctx)) {
                if (!Reminder.doneThisMonth(ctx)) Reminder.post(ctx)
                Reminder.schedule(ctx)
            }
            Maturities.ACTION -> Maturities.check(ctx)
            Birthdays.ACTION -> Birthdays.check(ctx)
            Interest.ACTION -> Interest.check(ctx)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (Reminder.enabled(ctx)) Reminder.schedule(ctx)
                if (Maturities.hasAny(ctx)) Maturities.schedule(ctx)
                if (Birthdays.hasAny(ctx)) Birthdays.schedule(ctx)
                if (Interest.hasAny(ctx)) Interest.schedule(ctx)
            }
        }
    }
}
