pragma Singleton
import QtQml

// Números no jeito brasileiro: "6,1 GB", "1,2 MB/s", "84 KB/s", "42:18"
QtObject {
    function decimal(v, casas) {
        return Number(v).toFixed(casas).replace(".", ",")
    }
    // arquivo, disco e download: 1 GB = 1000³, igual ao comum/tamanho.h
    function disco(v) {
        if (!(v >= 0)) return "—"
        if (v < 1000) return Math.round(v) + (Math.round(v) === 1 ? " byte" : " bytes")
        const u = [" KB", " MB", " GB", " TB"]; let i = 0; v /= 1000
        while (v >= 999.5 && i < 3) { v /= 1000; i++ }
        return decimal(v, i === 0 || v >= 99.95 ? 0 : 1).replace(/,0$/, "") + u[i]
    }
    function bytes(v) { return disco(v) }
    // memória do computador (1 GB = 1024³, como ela é vendida)
    function memoria(v) { const m = Number(v) / 1048576; return m >= 1000 ? decimal(m / 1024, 1) + " GB" : m >= 1 || m <= 0 ? Math.round(Math.max(0, m)) + " MB" : Math.round(m * 1024) + " KB" }      // sem casas nos MB
    function taxa(v) { return bytes(v) + "/s" }
    function por(v) { return Math.round(v) + "%" }
    function milhar(v) { return Number(Math.round(v)).toLocaleString(Qt.locale("pt_BR"), "f", 0) }   // sem ",00" (o QML põe duas casas)
    function duracao(ms) {
        const s = Math.max(0, Math.floor(ms / 1000))
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), ss = s % 60
        const dois = (n) => (n < 10 ? "0" : "") + n
        return h > 0 ? h + ":" + dois(m) + ":" + dois(ss) : m + ":" + dois(ss)
    }
    function tempoLigado(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        if (d > 0) return d + (d === 1 ? " dia, " : " dias, ") + h + " h"
        if (h > 0) return h + " h " + m + " min"
        return m + " min"
    }
}
