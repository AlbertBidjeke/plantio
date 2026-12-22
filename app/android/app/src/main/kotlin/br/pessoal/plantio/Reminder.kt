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

/**
 * Lembrete mensal do aporte: uma notificação no dia escolhido, às 9h. Tocar nela abre a tela de registrar.
 * Funciona sem servidor: o Android guarda o alarme e o refaz depois de reiniciar o celular.
 * No mês em que a pessoa já aplicou, o lembrete fica quieto.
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
    fun doneThisMonth(ctx: Context): Boolean {
        val now = ZonedDateTime.now()
        return prefs(ctx).getString("feito", null) == "%04d-%02d".format(now.year, now.monthValue)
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
        // Sem valores na notificação: a tela bloqueada não mostra quanto a pessoa tem.
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_plantio)
            .setColor(0xFF0F2340.toInt())
            .setContentTitle("Hora de plantar: aporte de $month")
            .setContentText("Toque para confirmar o que você aplicou.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(11, n)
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
