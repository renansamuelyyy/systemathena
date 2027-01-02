import QtQuick

// A senha das notas trancadas: criar, abrir, trocar. Uma só para todas elas.
Folha {
    id: f
    property string modo: ""          // criar | trancar | tirar | trocar
    property string depois: ""        // o que fazer quando a senha valer
    property bool erro: false
    property string naFila: ""        // Enter enquanto a anterior ainda era conferida: vai em seguida
    signal prontaPara(string o)
    function abrir(m) {
        depois = m === "trocar" ? "" : m; modo = m === "trocar" ? "trocar" : Notas.temSenha ? "abrir" : "criar"
        if (modo === "abrir" && Notas.destrancadas) { prontaPara(depois); return }
        s1.texto = ""; s2.texto = ""; s3.texto = ""; erro = false; dif.visible = false; aberta = true; s1.focar()
    }
    function ir() {
        dif.visible = false; erro = false
        if (modo === "criar") { if (s1.texto.length < 4) { dif.text = "Use pelo menos 4 letras ou números"; dif.visible = true; return } if (s1.texto !== s2.texto) { dif.text = "As duas senhas não são iguais"; dif.visible = true; return } Notas.criarSenha(s1.texto) }
        else if (modo === "abrir") { const t = s1.texto; if (!t) return; s1.texto = ""; if (Notas.ocupada) naFila = t; else Notas.destrancar(t) }
        else { if (s2.texto.length < 4) { dif.text = "Use pelo menos 4 letras ou números"; dif.visible = true; return } if (s2.texto !== s3.texto) { dif.text = "As duas senhas novas não são iguais"; dif.visible = true; return } Notas.trocarSenha(s1.texto, s2.texto) }
    }
    function pronto() { naFila = ""; if (!aberta) return; aberta = false; s1.texto = s2.texto = s3.texto = ""; if (depois) prontaPara(depois); depois = "" }
    function limpo() { erro = false; dif.visible = false }        // voltou a digitar: o vermelho sai
    function errada() { const t = naFila; naFila = ""; if (!aberta) return; if (modo === "abrir") { if (t) { Qt.callLater(Notas.destrancar, t); return } if (s1.texto) return } erro = true; s1.texto = ""; s1.focar() }
    onFora: if (!Notas.ocupada) aberta = false
    Traco { nome: "cadeado"; tamanho: 26; cor: Tema.escuro ? "#F0B429" : "#B27C00" }
    Texto { width: parent.width; wrapMode: Text.WordWrap; text: f.modo === "criar" ? "Crie a senha das notas" : f.modo === "trocar" ? "Trocar a senha das notas" : "Senha das notas"; tamanho: 16; peso: 700 }
    Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 12.5; alturaLinha: 18; cor: Tema.tx62; text: f.modo === "criar" ? "Ela abre todas as notas trancadas. Se você esquecer, não há como recuperar o que está nelas: nem você, nem ninguém." : f.modo === "trocar" ? "As notas trancadas passam a abrir com a senha nova." : "Digite a senha das notas trancadas." }
    Campo { id: s1; onEditado: f.limpo(); width: parent.width; segredo: true; dica: f.modo === "trocar" ? "Senha de agora" : "Senha"; onConfirmado: f.modo === "abrir" ? f.ir() : s2.focar() }
    Campo { id: s2; onEditado: f.limpo(); visible: f.modo !== "abrir"; width: parent.width; segredo: true; dica: f.modo === "trocar" ? "Senha nova" : "Repita a senha"; onConfirmado: f.modo === "trocar" ? s3.focar() : f.ir() }
    Campo { id: s3; onEditado: f.limpo(); visible: f.modo === "trocar"; width: parent.width; segredo: true; dica: "Repita a senha nova"; onConfirmado: f.ir() }
    Texto { visible: f.erro; text: "Senha errada. Tente de novo"; tamanho: 12.5; cor: "#D92D20" }
    Texto { id: dif; visible: false; tamanho: 12.5; cor: "#D92D20" }
    Row {
        anchors.right: parent.right; spacing: 8
        Acao { texto: "Cancelar"; secundario: true; ativo: !Notas.ocupada; onClicado: f.aberta = false }
        Acao { texto: Notas.ocupada ? "Um instante…" : f.modo === "criar" ? "Criar" : f.modo === "trocar" ? "Trocar" : "Abrir"; ativo: !Notas.ocupada; onClicado: f.ir() }
    }
}
