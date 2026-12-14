package br.com.branding7.sistemab7;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Base64;
import android.view.View;
import android.webkit.MimeTypeMap;
import android.webkit.WebView;
import android.widget.Toast;
import androidx.activity.OnBackPressedCallback;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;
import androidx.core.content.FileProvider;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import androidx.webkit.JavaScriptReplyProxy;
import androidx.webkit.WebMessageCompat;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;
import androidx.core.splashscreen.SplashScreen;
import com.getcapacitor.BridgeActivity;
import com.getcapacitor.WebViewListener;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Collections;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.json.JSONArray;
import org.json.JSONObject;

/*
 * App Android do Sistema B7.
 *
 * As telas do sistema (index.html, js/, styles/, assets/) vão DENTRO do
 * APK: o GitHub Actions copia o site para www/ a cada publicação no main e
 * gera um APK novo. A internet só serve para o login e os dados (Supabase).
 *
 * Aqui fica o que o WebView não faz sozinho:
 *   • salvar arquivo baixado (backup, arte, PDF, imagem) em Downloads;
 *   • imprimir (window.print não existe no WebView);
 *   • "voltar" do aparelho: volta uma tela; na primeira, minimiza;
 *   • conferir se saiu APK novo e instalar por cima;
 *   • teleprompter com câmera: o vídeo chega em partes e vai direto para a
 *     galeria (Filmes/Sistema B7), sem passar inteiro pela memória;
 *   • canal "Avisos do B7" das notificações (Firebase, plugin do Capacitor);
 *   • barras do Android transparentes: o B7 desenha por trás delas e cada
 *     tela se afasta com env(safe-area-inset-*) (SystemBars do Capacitor no
 *     modo "css"); aqui só a cor dos ícones (claros/escuros) muda;
 *   • widget "Hoje no B7" (WidgetHoje.java): recebe daqui a chave dele;
 *   • aviso que chega com o app aberto: o Android não mostra sozinho, então
 *     o app mostra (mostrarAviso), e o toque abre a tela do aviso;
 *   • abertura: UMA só — a mesma do site, a que a pessoa escolheu em
 *     Configurações. A abertura do Android é só o céu escuro dela, sem
 *     ícone, e sai no instante em que a abertura do sistema aparece por
 *     baixo (aviso "aberturaVisivel", do index.html): sem emenda.
 * O lado das telas está em js/app-nativo.js. A ponte (B7Nativo) só existe
 * para as telas do próprio app (ORIGEM): um iframe de fora não a enxerga.
 */
public class MainActivity extends BridgeActivity {

    /* zzz165: ícone escolhido pela pessoa — liga um apelido, desliga os outros */
    static final String[] ICONES = { "Padrao", "Noite", "Oceano", "Floresta", "PorDoSol", "Rosa", "Dourado" };

    boolean trocarIcone(String nome) {
        boolean existe = false;
        for (String n : ICONES) if (n.equals(nome)) existe = true;
        if (!existe) return false;
        android.content.pm.PackageManager pm = getPackageManager();
        /* primeiro liga o novo, depois desliga os outros: nunca fica sem ícone */
        pm.setComponentEnabledSetting(new android.content.ComponentName(this, getPackageName() + ".Icone" + nome),
            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.content.pm.PackageManager.DONT_KILL_APP);
        for (String n : ICONES) {
            if (n.equals(nome)) continue;
            pm.setComponentEnabledSetting(new android.content.ComponentName(this, getPackageName() + ".Icone" + n),
                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, android.content.pm.PackageManager.DONT_KILL_APP);
        }
        return true;
    }

    String iconeAtual() {
        android.content.pm.PackageManager pm = getPackageManager();
        for (String n : ICONES) {
            int st = pm.getComponentEnabledSetting(new android.content.ComponentName(this, getPackageName() + ".Icone" + n));
            if (st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED) return n;
        }
        return "Padrao";
    }

    /* zzz170: "Enviar no WhatsApp" — escolhe o vídeo e manda para o
       WhatsApp como DOCUMENTO (tipo genérico: o WhatsApp não recomprime),
       com a mensagem de legenda. A pessoa escolhe o grupo e envia. */
    String waTexto = null;
    final androidx.activity.result.ActivityResultLauncher<String[]> escolherVideo =
        registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.OpenDocument(), uri -> {
            String t = waTexto;
            waTexto = null;
            if (uri != null) compartilharWhats(t, uri);
        });

    void compartilharWhats(String texto, Uri arquivo) {
        Intent i = new Intent(Intent.ACTION_SEND);
        if (arquivo != null) {
            i.setType("application/octet-stream");
            i.putExtra(Intent.EXTRA_STREAM, arquivo);
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } else {
            i.setType("text/plain");
        }
        if (texto != null && !texto.isEmpty()) i.putExtra(Intent.EXTRA_TEXT, texto);
        /* um WhatsApp só instalado: vai direto; os dois (normal e Business): pergunta */
        String alvo = null;
        int quantos = 0;
        for (String pkg : new String[] { "com.whatsapp.w4b", "com.whatsapp" }) {
            if (getPackageManager().getLaunchIntentForPackage(pkg) != null) { quantos++; if (alvo == null) alvo = pkg; }
        }
        try {
            if (quantos == 1) { i.setPackage(alvo); startActivity(i); }
            else startActivity(Intent.createChooser(i, "Enviar no WhatsApp"));
        } catch (Exception e) {
            Toast.makeText(this, "Não encontrei o WhatsApp neste celular.", Toast.LENGTH_SHORT).show();
        }
    }

    static final String ORIGEM = "https://localhost";
    static final String RELEASES = "https://api.github.com/repos/branding7dados-lab/sistema-b7/releases/latest";
    static final String APK = "https://github.com/branding7dados-lab/sistema-b7/releases/latest/download/sistema-b7.apk";
    static final String SITE_AUTH = "https://sistema.branding7.com.br/js/auth.js";

    static final String EXTRA_LINK = "b7_link";
    static final String EXTRA_ID = "b7_id";

    /* cor dos ícones das barras — o site manda ("barras") */
    boolean iconesClaros = true;
    /* aviso tocado com o app fechado: a tela pede quando terminar de abrir */
    String linkPendente = null;
    String idPendente = null;

    /* zzz297: conversa aberta na tela agora (a tela avisa) e app na frente:
       o aviso dessa conversa não toca (AvisoConversa) */
    static volatile String conversaAberta = "";
    static volatile boolean naFrente = false;

    /* a abertura do Android segura até a do sistema aparecer (ou 3 s) */
    volatile boolean telasProntas = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        SplashScreen abertura = SplashScreen.installSplashScreen(this);
        long inicioAbertura = System.currentTimeMillis();
        abertura.setKeepOnScreenCondition(() -> !telasProntas && System.currentTimeMillis() - inicioAbertura < 3000);
        /* mesma cor por baixo: sai seca, sem animação (a do sistema já está andando) */
        abertura.setOnExitAnimationListener(tela -> tela.remove());
        super.onCreate(savedInstanceState);
        if (bridge == null) { telasProntas = true; return; }
        bridge.addWebViewListener(new WebViewListener() {
            /* rede de segurança: página pronta sem o aviso da abertura */
            @Override
            public void onPageLoaded(WebView webView) { webView.postDelayed(() -> telasProntas = true, 400); }
            @Override
            public void onReceivedError(WebView webView) { telasProntas = true; }
        });

        criarCanalDeAvisos();
        AvisoConversa.criarCanal(this);

        /* aberto pelo widget ou por um atalho do ícone com o app fechado:
           o link espera a página pedir ("linkPendente") */
        Intent inicio = getIntent();
        String linkInicial = inicio == null ? null : inicio.getStringExtra(EXTRA_LINK);
        if (linkInicial != null && !linkInicial.isEmpty()) {
            linkPendente = linkInicial;
            idPendente = inicio.getStringExtra(EXTRA_ID);
            inicio.removeExtra(EXTRA_LINK);
        }

        WebView web = bridge.getWebView();
        /* v3.2.0: aberto pela volta do Google com o app fechado */
        if (voltaDoGoogle(inicio)) inicio.setData(null);
        /* o som da abertura toca sem precisar de um toque antes */
        web.getSettings().setMediaPlaybackRequiresUserGesture(false);
        web.setBackgroundColor(Color.parseColor("#02030C"));   /* 5.24.4: o fundo das aberturas Cine */
        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            Nativo nativo = new Nativo(this, web);
            WebViewCompat.addWebMessageListener(web, "B7Nativo", Collections.singleton(ORIGEM),
                (view, msg, origem, principal, resposta) -> nativo.receber(msg, resposta));
        }

        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                if (web.canGoBack()) web.goBack();
                else moveTaskToBack(true);
            }
        });
    }

    /* ícones das barras claros (tela escura atrás) ou escuros */
    void pintarBarras() {
        View decor = getWindow().getDecorView();
        WindowInsetsControllerCompat c = WindowCompat.getInsetsController(getWindow(), decor);
        c.setAppearanceLightStatusBars(!iconesClaros);
        c.setAppearanceLightNavigationBars(!iconesClaros);
    }

    /* aviso do B7 aparece no topo da tela, com som (importância alta) */
    void criarCanalDeAvisos() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationChannel c = new NotificationChannel("avisos", "Avisos do B7", NotificationManager.IMPORTANCE_HIGH);
        c.setDescription("Demandas, aprovações, conversas e lembretes de gravação");
        c.enableVibration(true);
        NotificationManager nm = getSystemService(NotificationManager.class);
        if (nm != null) nm.createNotificationChannel(c);
    }

    /* aviso que chegou com o app aberto: mostra na barra de notificações o
       mesmo cartão de quando o app está fechado — imagem grande (b7-arte),
       logo do cliente e os botões do aviso. Roda fora da linha da tela
       (baixa as imagens). */
    void mostrarAviso(String titulo, String corpo, String link, String id, String imagem, String logo, String acoes) {
        int codigo = (id == null || id.isEmpty()) ? (int) System.currentTimeMillis() : id.hashCode();
        NotificationCompat.Builder n = new NotificationCompat.Builder(this, "avisos")
            .setSmallIcon(R.drawable.ic_notificacao)
            .setColor(Color.parseColor("#D63384"))
            .setContentTitle(titulo == null || titulo.isEmpty() ? "Sistema B7" : titulo)
            .setContentText(corpo)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(intencao(link, id, codigo));
        Bitmap grande = imagemDe(imagem);
        Bitmap marca = imagemDe(logo);
        if (marca != null) n.setLargeIcon(marca);
        if (grande != null) {
            NotificationCompat.BigPictureStyle estilo = new NotificationCompat.BigPictureStyle().bigPicture(grande).setSummaryText(corpo);
            if (marca == null) n.setLargeIcon(grande);
            estilo.bigLargeIcon((Bitmap) null);
            n.setStyle(estilo);
        } else {
            n.setStyle(new NotificationCompat.BigTextStyle().bigText(corpo));
        }
        try {
            JSONArray lista = new JSONArray(acoes == null || acoes.isEmpty() ? "[]" : acoes);
            for (int i = 0; i < Math.min(3, lista.length()); i++) {
                JSONObject ac = lista.getJSONObject(i);
                n.addAction(0, ac.optString("rotulo", "Abrir"), intencao(ac.optString("link", link), id, codigo + 1 + i));
            }
        } catch (Exception e) {
            /* sem botões */
        }
        try {
            NotificationManagerCompat.from(this).notify(codigo, n.build());
        } catch (SecurityException e) {
            /* sem permissão de notificação: o sino do app já mostra */
        }
    }

    PendingIntent intencao(String link, String id, int codigo) {
        Intent abrir = new Intent(this, MainActivity.class)
            .setAction("b7.aviso." + codigo)
            .putExtra(EXTRA_LINK, link == null ? "" : link)
            .putExtra(EXTRA_ID, id == null ? "" : id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        return PendingIntent.getActivity(this, codigo, abrir, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    /* imagem do aviso (só https, até 3 MB); falhou = aviso sem imagem */
    static Bitmap imagemDe(String endereco) {
        if (endereco == null || !endereco.startsWith("https://")) return null;
        try {
            byte[] b = baixar(endereco);
            if (b.length > 3 * 1024 * 1024) return null;
            return BitmapFactory.decodeByteArray(b, 0, b.length);
        } catch (Exception e) {
            return null;
        }
    }

    /* foi para segundo plano: o som da abertura (js/abertura-som.js) cala
       na hora — o WebView não para o áudio sozinho */
    @Override
    public void onResume() {
        super.onResume();
        naFrente = true;
        /* voltou para a conversa que estava aberta: o aviso dela sai da barra */
        if (!conversaAberta.isEmpty()) AvisoConversa.tirar(this, conversaAberta);
    }

    @Override
    public void onPause() {
        super.onPause();
        naFrente = false;
        if (bridge != null && bridge.getWebView() != null) {
            bridge.getWebView().evaluateJavascript("window.B7Pausou && window.B7Pausou()", null);
        }
    }

    /* toque num aviso mostrado pelo app: abre a tela dele */
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        if (voltaDoGoogle(intent)) return;
        String link = intent == null ? null : intent.getStringExtra(EXTRA_LINK);
        if (link == null || link.isEmpty()) return;
        linkPendente = link;
        idPendente = intent.getStringExtra(EXTRA_ID);
        intent.removeExtra(EXTRA_LINK);
        if (bridge == null || bridge.getWebView() == null) return;
        String js = "window.B7AppAbrir ? (B7AppAbrir(" + JSONObject.quote(link) + "," + JSONObject.quote(idPendente == null ? "" : idPendente) + "), true) : false";
        bridge.getWebView().evaluateJavascript(js, r -> { if ("true".equals(r)) { linkPendente = null; idPendente = null; } });
    }

    /* v3.2.0 — volta do login com Google: sistemab7://google?code=… (ou ?error=…).
       Recarrega as telas com o código na URL; js/seguranca.js (retornoOAuth)
       troca pela sessão com a chave que o app guardou ao abrir o Google. */
    private boolean voltaDoGoogle(Intent intent) {
        Uri d = intent == null ? null : intent.getData();
        if (d == null || !"sistemab7".equals(d.getScheme()) || !"google".equals(d.getHost())) return false;
        String q = d.getEncodedQuery();
        if (q == null || q.isEmpty() || bridge == null || bridge.getWebView() == null) return true;
        String destino = ORIGEM + "/?" + q;
        bridge.getWebView().post(() -> bridge.getWebView().loadUrl(destino));
        return true;
    }

    /* o SystemBars do Capacitor muda os ícones ao girar ou trocar o tema
       do aparelho: devolve a cor certa logo depois */
    @Override
    public void onConfigurationChanged(Configuration nova) {
        super.onConfigurationChanged(nova);
        final View decor = getWindow().getDecorView();
        decor.post(this::pintarBarras);
        /* 4.27.0: ao girar (paisagem ↔ retrato) o WebView às vezes fica com
           as margens das barras e a largura da posição anterior — a tela
           "bugava toda". Pede as margens de novo (o SystemBars reinjeta
           --safe-area-inset-*) e manda a página se medir outra vez, agora e
           quando o giro termina de assentar. */
        final Runnable assentar = () -> {
            try {
                androidx.core.view.ViewCompat.requestApplyInsets(decor);
                if (bridge != null && bridge.getWebView() != null) {
                    bridge.getWebView().requestLayout();
                    bridge.getWebView().evaluateJavascript("window.B7Girou && window.B7Girou()", null);
                }
            } catch (Exception e) { /* sem a correção, segue como antes */ }
        };
        decor.post(assentar);
        decor.postDelayed(assentar, 350);
        decor.postDelayed(assentar, 900);
    }

    static class Nativo {
        private final MainActivity act;
        private final WebView web;
        private volatile boolean baixando = false;
        /* vídeo do teleprompter sendo gravado: uma fila só, na ordem */
        private final ExecutorService fila = Executors.newSingleThreadExecutor();
        private Uri videoUri = null;
        private File videoArquivo = null;
        private OutputStream videoSaida = null;
        /* 4.46.5: arquivo baixado chegando em partes (mesma fila do vídeo) */
        private Uri arqUri = null;
        private File arqArquivo = null;
        private OutputStream arqSaida = null;
        private String arqNome = null, arqMime = null, arqOnde = null;
        /* 4.14.0: câmera nativa do teleprompter */
        private CameraNativa cam = null;

        Nativo(MainActivity act, WebView web) {
            this.act = act;
            this.web = web;
        }

        /* mensagens das telas: {"id", "acao", ...}; responde {"id", "ok", ...} */
        void receber(WebMessageCompat msg, JavaScriptReplyProxy resposta) {
            /* pedaço do vídeo em binário: só acrescenta, sem resposta */
            if (msg.getType() == WebMessageCompat.TYPE_ARRAY_BUFFER) {
                byte[] parte = msg.getArrayBuffer();
                fila.execute(() -> escreverVideo(parte));
                return;
            }
            JSONObject m;
            try {
                m = new JSONObject(msg.getData());
            } catch (Exception e) {
                return;
            }
            String id = m.optString("id");
            String acao = m.optString("acao");
            /* 5.24.5: PDF vetorial do roteiro (impressão do WebView direto num arquivo, em Downloads) */
            if (acao.equals("pdfVetorial")) { act.runOnUiThread(() -> pdfVetorial(m.optString("nome"), id, resposta)); return; }
            /* a abertura do sistema já está na tela: a do Android sai */
            if (acao.equals("aberturaVisivel")) { act.telasProntas = true; return; }
            /* 4.14.0: câmera nativa (thread da interface; a resposta vem quando terminar) */
            if (acao.startsWith("cam")) { act.runOnUiThread(() -> camera(acao, m, id, resposta)); return; }
            /* vídeo: tudo pela mesma fila, para respeitar a ordem das partes */
            if (acao.startsWith("video")) {
                fila.execute(() -> {
                    JSONObject r = new JSONObject();
                    boolean ok = false;
                    try {
                        switch (acao) {
                            case "videoInicio": ok = abrirVideo(m.optString("nome"), m.optString("tipo")); break;
                            case "videoParte": escreverVideo(Base64.decode(m.optString("base64"), Base64.DEFAULT)); ok = true; break;
                            case "videoFim": ok = fecharVideo(r); break;
                            case "videoCancelar": cancelarVideo(); ok = true; break;
                        }
                    } catch (Exception e) {
                        ok = false;
                    }
                    boolean fim = ok;
                    act.runOnUiThread(() -> responder(resposta, id, fim, r));
                });
                return;
            }
            /* 4.46.5: download em partes, fora da linha da tela (antes o arquivo
               inteiro vinha numa mensagem só e travava/derrubava o app) */
            if (acao.startsWith("arquivo") || acao.equals("salvar")) {
                fila.execute(() -> {
                    JSONObject r = new JSONObject();
                    boolean ok = false;
                    try {
                        switch (acao) {
                            case "arquivoInicio": ok = abrirArquivo(m.optString("nome"), m.optString("tipo")); break;
                            case "arquivoParte": ok = escreverArquivo(Base64.decode(m.optString("base64"), Base64.DEFAULT)); break;
                            case "arquivoFim": ok = fecharArquivo(r); break;
                            case "arquivoCancelar": cancelarArquivo(); ok = true; break;
                            case "salvar": ok = salvar(m.optString("base64"), m.optString("nome"), m.optString("tipo")); break;
                        }
                    } catch (Exception e) {
                        ok = false;
                        if (!acao.equals("arquivoCancelar")) cancelarArquivo();
                    }
                    boolean fim = ok;
                    act.runOnUiThread(() -> responder(resposta, id, fim, r));
                });
                return;
            }
            /* o que usa a internet roda fora da linha da tela */
            if (acao.equals("conferirApk") || acao.equals("versaoSite") || acao.equals("instalarApk")) {
                new Thread(() -> {
                    JSONObject r = new JSONObject();
                    boolean ok;
                    try {
                        if (acao.equals("conferirApk")) ok = conferirApk(r);
                        else if (acao.equals("versaoSite")) ok = versaoSite(r);
                        else ok = instalarApk();
                    } catch (Exception e) {
                        ok = false;
                    }
                    boolean fim = ok;
                    act.runOnUiThread(() -> responder(resposta, id, fim, r));
                }).start();
                return;
            }
            boolean ok = false;
            JSONObject extra = new JSONObject();
            try {
                switch (acao) {
                    case "versao":
                        ok = true;
                        break;
                    case "salvar":
                        ok = salvar(m.optString("base64"), m.optString("nome"), m.optString("tipo"));
                        break;
                    case "telaCheia":
                        telaCheia(m.optBoolean("ligar"));
                        ok = true;
                        break;
                    case "barras":
                        barras(m.optBoolean("claras"));
                        ok = true;
                        break;
                    case "mostrarAviso":
                        new Thread(() -> act.mostrarAviso(m.optString("titulo"), m.optString("corpo"), m.optString("link"),
                            m.optString("id"), m.optString("imagem"), m.optString("logo"), m.optString("acoes"))).start();
                        ok = true;
                        break;
                    case "conversaAberta":
                        MainActivity.conversaAberta = m.optString("id", "");
                        if (!MainActivity.conversaAberta.isEmpty()) AvisoConversa.tirar(act, MainActivity.conversaAberta);
                        ok = true;
                        break;
                    case "widgetToken":
                        WidgetHoje.guardarChave(act, m.optString("token"), m.optString("url"), m.optString("anon"));
                        ok = true;
                        break;
                    case "widgetEstado":
                        extra.put("temChave", WidgetHoje.temChave(act));
                        extra.put("temWidget", WidgetHoje.temWidget(act));
                        extra.put("perfil", WidgetHoje.prefs(act).getString("perfil", ""));
                        ok = true;
                        break;
                    case "widgetPerfil":
                        WidgetHoje.prefs(act).edit().putString("perfil", m.optString("perfil")).apply();
                        ok = true;
                        break;
                    case "widgetAtualizar":
                        WidgetHoje.agendar(act);
                        WidgetHoje.atualizarAgora(act);
                        ok = true;
                        break;
                    case "widgetSair":
                        WidgetHoje.sair(act);
                        ok = true;
                        break;
                    case "linkPendente":
                        if (act.linkPendente != null) {
                            extra.put("link", act.linkPendente);
                            extra.put("aviso", act.idPendente == null ? "" : act.idPendente);
                            act.linkPendente = null;
                            act.idPendente = null;
                        }
                        ok = true;
                        break;
                    case "imprimir":
                        imprimir(m.optString("titulo"));
                        ok = true;
                        break;
                    case "abrirFora":
                        ok = abrirFora(m.optString("url"));
                        break;
                    case "icone":
                        ok = act.trocarIcone(m.optString("nome"));
                        break;
                    case "whatsCompartilhar": {
                        String texto = m.optString("texto");
                        boolean comArquivo = m.optBoolean("arquivo");
                        act.runOnUiThread(() -> {
                            if (comArquivo) {
                                act.waTexto = texto;
                                try { act.escolherVideo.launch(new String[] { "video/*", "*/*" }); }
                                catch (Exception e) { act.waTexto = null; act.compartilharWhats(texto, null); }
                            } else {
                                act.compartilharWhats(texto, null);
                            }
                        });
                        ok = true;
                        break;
                    }
                    case "iconeAtual":
                        extra.put("nome", act.iconeAtual());
                        ok = true;
                        break;
                }
            } catch (Exception e) {
                ok = false;
            }
            responder(resposta, id, ok, extra);
        }

        private void camera(String acao, JSONObject m, String id, JavaScriptReplyProxy resposta) {
            JSONObject extra = new JSONObject();
            try {
                if (cam == null) cam = new CameraNativa(act, web);
                switch (acao) {
                    case "camAbrir": {
                        if (!cam.temPermissao()) { cam.pedirPermissao(); extra.put("motivo", "permissao"); responder(resposta, id, false, extra); return; }
                        final boolean frente = m.optBoolean("frente", true);
                        com.google.common.util.concurrent.ListenableFuture<androidx.camera.lifecycle.ProcessCameraProvider> f =
                            androidx.camera.lifecycle.ProcessCameraProvider.getInstance(act);
                        f.addListener(() -> {
                            JSONObject r = new JSONObject();
                            boolean ok = false;
                            try { cam.abrir(f.get(), frente); r.put("recursos", cam.info); ok = true; }
                            catch (Exception e) { try { r.put("erro", String.valueOf(e.getMessage())); } catch (Exception e2) {} }
                            responder(resposta, id, ok, r);
                        }, androidx.core.content.ContextCompat.getMainExecutor(act));
                        return;
                    }
                    case "camFechar": cam.fechar(); break;
                    case "camTrocar": cam.trocar(); extra.put("recursos", cam.info); break;
                    case "camGravar": if (!cam.gravar(m.optString("nome"))) { responder(resposta, id, false, extra); return; } break;
                    case "camParar": cam.parar(); break;
                    default: responder(resposta, id, false, extra); return;
                }
                responder(resposta, id, true, extra);
            } catch (Exception e) {
                responder(resposta, id, false, extra);
            }
        }

        /* a página já está com as folhas montadas em #area-impressao (styles/print.css isola a área):
           o WebView imprime em PDF vetorial, A4 sem margem, e o arquivo vai para Downloads como os outros */
        private void pdfVetorial(String nome, String id, JavaScriptReplyProxy resposta) {
            try {
                android.webkit.WebView web = act.bridge.getWebView();
                android.print.PrintDocumentAdapter adaptador = web.createPrintDocumentAdapter(nome);
                android.print.PrintAttributes atributos = new android.print.PrintAttributes.Builder()
                    .setMediaSize(android.print.PrintAttributes.MediaSize.ISO_A4)
                    .setResolution(new android.print.PrintAttributes.Resolution("b7", "b7", 600, 600))
                    .setMinMargins(android.print.PrintAttributes.Margins.NO_MARGINS)
                    .setColorMode(android.print.PrintAttributes.COLOR_MODE_COLOR).build();
                final java.io.File arq = new java.io.File(act.getCacheDir(), "b7-roteiro-" + System.currentTimeMillis() + ".pdf");
                android.print.PdfB7.gravar(adaptador, atributos, arq, new android.print.PdfB7.Fim() {
                    @Override public void pronto() {
                        fila.execute(() -> {
                            boolean ok = false;
                            try {
                                java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
                                try (java.io.FileInputStream in = new java.io.FileInputStream(arq)) {
                                    byte[] buf = new byte[65536]; int n;
                                    while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
                                }
                                ok = b.size() > 0 && salvar(Base64.encodeToString(b.toByteArray(), Base64.NO_WRAP), nome, "application/pdf");
                            } catch (Exception e) {
                                ok = false;
                            }
                            arq.delete();
                            boolean fim = ok;
                            act.runOnUiThread(() -> responder(resposta, id, fim, new JSONObject()));
                        });
                    }
                    @Override public void falhou(String motivo) {
                        arq.delete();
                        act.runOnUiThread(() -> responder(resposta, id, false, new JSONObject()));
                    }
                });
            } catch (Throwable t) {
                responder(resposta, id, false, new JSONObject());
            }
        }

        private void responder(JavaScriptReplyProxy resposta, String id, boolean ok, JSONObject r) {
            try {
                r.put("id", id);
                r.put("ok", ok);
                r.put("versao", BuildConfig.VERSION_NAME);
                r.put("codigo", BuildConfig.VERSION_CODE);
                r.put("firebase", BuildConfig.TEM_FIREBASE);
                r.put("binario", WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_ARRAY_BUFFER));
                r.put("camNativa", true);
                r.put("arquivos", true);
                r.put("pdf", true);
                resposta.postMessage(r.toString());
            } catch (Exception e) {
                /* a tela já saiu */
            }
        }

        /* ---------------------------------------------------- APK novo */

        /* último APK publicado (tag app-v<código>) */
        private boolean conferirApk(JSONObject r) throws Exception {
            JSONObject rel = new JSONObject(new String(baixar(RELEASES), "UTF-8"));
            Matcher mt = Pattern.compile("^app-v(\\d+)$").matcher(rel.optString("tag_name"));
            if (!mt.find()) return false;
            r.put("ultimo", Integer.parseInt(mt.group(1)));
            r.put("ultimoNome", rel.optString("name"));
            return true;
        }

        /* versão que o site publicado está servindo (para "Atualizar todos") */
        private boolean versaoSite(JSONObject r) throws Exception {
            String js = new String(baixar(SITE_AUTH + "?t=" + System.currentTimeMillis()), "UTF-8");
            Matcher mt = Pattern.compile("VERSAO\\s*=\\s*'([^']+)'").matcher(js);
            if (!mt.find()) return false;
            r.put("site", mt.group(1));
            return true;
        }

        /* baixa o APK mais novo e abre o instalador do Android */
        private boolean instalarApk() throws Exception {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !act.getPackageManager().canRequestPackageInstalls()) {
                /* primeira vez: o Android pede para liberar "instalar apps" para o B7 */
                act.runOnUiThread(() -> {
                    Toast.makeText(act, "Libere \"Permitir desta fonte\" e toque em Instalar de novo.", Toast.LENGTH_LONG).show();
                    act.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + act.getPackageName())));
                });
                return false;
            }
            if (baixando) return false;
            baixando = true;
            try {
                act.runOnUiThread(() -> Toast.makeText(act, "Baixando a versão nova do app…", Toast.LENGTH_SHORT).show());
                File dir = new File(act.getCacheDir(), "apk");
                dir.mkdirs();
                File f = new File(dir, "sistema-b7.apk");
                try (FileOutputStream os = new FileOutputStream(f)) {
                    os.write(baixar(APK));
                }
                Uri uri = FileProvider.getUriForFile(act, act.getPackageName() + ".fileprovider", f);
                Intent i = new Intent(Intent.ACTION_VIEW);
                i.setDataAndType(uri, "application/vnd.android.package-archive");
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
                act.runOnUiThread(() -> act.startActivity(i));
                return true;
            } finally {
                baixando = false;
            }
        }

        /* ------------------------------------------- vídeo (teleprompter) */

        private boolean abrirVideo(String nome, String tipo) throws Exception {
            cancelarVideo();
            String mime = (tipo == null || tipo.isEmpty()) ? "video/mp4" : tipo.split(";")[0];
            String arquivo = nomeSeguro(nome, mime);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ContentValues v = new ContentValues();
                v.put(MediaStore.Video.Media.DISPLAY_NAME, arquivo);
                v.put(MediaStore.Video.Media.MIME_TYPE, mime);
                v.put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/Sistema B7");
                v.put(MediaStore.Video.Media.IS_PENDING, 1);
                videoUri = act.getContentResolver().insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, v);
                if (videoUri == null) throw new Exception("sem acesso à galeria");
                videoSaida = act.getContentResolver().openOutputStream(videoUri);
            } else {
                File dir = act.getExternalFilesDir(Environment.DIRECTORY_MOVIES);
                if (dir == null) dir = act.getFilesDir();
                videoArquivo = new File(dir, arquivo);
                videoSaida = new FileOutputStream(videoArquivo);
            }
            return videoSaida != null;
        }

        private void escreverVideo(byte[] parte) {
            try {
                if (videoSaida != null && parte != null) videoSaida.write(parte);
            } catch (Exception e) {
                /* falhou no meio: o fim avisa */
                cancelarVideo();
            }
        }

        private boolean fecharVideo(JSONObject r) throws Exception {
            if (videoSaida == null) return false;
            videoSaida.close();
            videoSaida = null;
            if (videoUri != null) {
                ContentValues v = new ContentValues();
                v.put(MediaStore.Video.Media.IS_PENDING, 0);
                act.getContentResolver().update(videoUri, v, null, null);
            }
            videoUri = null;
            videoArquivo = null;
            r.put("onde", "Galeria → Filmes → Sistema B7");
            act.runOnUiThread(() -> Toast.makeText(act, "Vídeo salvo na galeria (Filmes/Sistema B7)", Toast.LENGTH_LONG).show());
            return true;
        }

        private void cancelarVideo() {
            try { if (videoSaida != null) videoSaida.close(); } catch (Exception e) { /* nada */ }
            videoSaida = null;
            try { if (videoUri != null) act.getContentResolver().delete(videoUri, null, null); } catch (Exception e) { /* nada */ }
            if (videoArquivo != null) videoArquivo.delete();
            videoUri = null;
            videoArquivo = null;
        }

        /* ---------------------------------------------------- arquivos */

        /* 4.46.5: download em partes. Imagem → Galeria (Imagens/Sistema B7),
           vídeo → Galeria (Filmes/Sistema B7), o resto → Downloads/Sistema B7. */
        private boolean abrirArquivo(String nome, String tipo) throws Exception {
            cancelarArquivo();
            String t = limparTipo(tipo);
            String arquivo = nomeSeguro(nome, t);
            String mime = t.isEmpty() ? adivinharTipo(arquivo) : t;
            arqNome = arquivo;
            arqMime = mime;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ContentValues v = new ContentValues();
                Uri colecao;
                if (mime.startsWith("image/")) {
                    colecao = MediaStore.Images.Media.EXTERNAL_CONTENT_URI;
                    v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Sistema B7");
                    arqOnde = "Galeria (Imagens/Sistema B7)";
                } else if (mime.startsWith("video/")) {
                    colecao = MediaStore.Video.Media.EXTERNAL_CONTENT_URI;
                    v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/Sistema B7");
                    arqOnde = "Galeria (Filmes/Sistema B7)";
                } else {
                    colecao = MediaStore.Downloads.EXTERNAL_CONTENT_URI;
                    v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Sistema B7");
                    arqOnde = "Downloads/Sistema B7";
                }
                v.put(MediaStore.MediaColumns.DISPLAY_NAME, arquivo);
                v.put(MediaStore.MediaColumns.MIME_TYPE, mime);
                v.put(MediaStore.MediaColumns.IS_PENDING, 1);
                try {
                    arqUri = act.getContentResolver().insert(colecao, v);
                } catch (Exception e) {
                    /* tipo que a coleção não aceita: vai como arquivo genérico para Downloads */
                    v.put(MediaStore.MediaColumns.MIME_TYPE, "application/octet-stream");
                    v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Sistema B7");
                    arqOnde = "Downloads/Sistema B7";
                    arqUri = act.getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
                }
                if (arqUri == null) throw new Exception("sem acesso a Downloads");
                arqSaida = act.getContentResolver().openOutputStream(arqUri);
            } else {
                File dir = act.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
                if (dir == null) dir = act.getFilesDir();
                arqArquivo = new File(dir, arquivo);
                arqSaida = new FileOutputStream(arqArquivo);
                arqOnde = "pasta do app";
            }
            return arqSaida != null;
        }

        private boolean escreverArquivo(byte[] parte) throws Exception {
            if (arqSaida == null) return false;
            if (parte != null) arqSaida.write(parte);
            return true;
        }

        private boolean fecharArquivo(JSONObject r) throws Exception {
            if (arqSaida == null) return false;
            arqSaida.close();
            arqSaida = null;
            Uri uri;
            if (arqUri != null) {
                ContentValues v = new ContentValues();
                v.put(MediaStore.MediaColumns.IS_PENDING, 0);
                act.getContentResolver().update(arqUri, v, null, null);
                uri = arqUri;
            } else {
                uri = FileProvider.getUriForFile(act, act.getPackageName() + ".fileprovider", arqArquivo);
            }
            final String nome = arqNome, mime = arqMime, onde = arqOnde;
            r.put("onde", onde);
            arqUri = null;
            arqArquivo = null;
            act.runOnUiThread(() -> {
                Toast.makeText(act, "Salvo em " + onde + ": " + nome, Toast.LENGTH_LONG).show();
                abrir(uri, mime);
            });
            return true;
        }

        private void cancelarArquivo() {
            try { if (arqSaida != null) arqSaida.close(); } catch (Exception e) { /* nada */ }
            arqSaida = null;
            try { if (arqUri != null) act.getContentResolver().delete(arqUri, null, null); } catch (Exception e) { /* nada */ }
            if (arqArquivo != null) arqArquivo.delete();
            arqUri = null;
            arqArquivo = null;
        }

        /* conteúdo em base64 (sem o prefixo data:) → Downloads, e abre */
        boolean salvar(String base64, String nome, String tipo) {
            try {
                byte[] dados = Base64.decode(base64, Base64.DEFAULT);
                String t = limparTipo(tipo);
                String arquivo = nomeSeguro(nome, t);
                String mime = t.isEmpty() ? adivinharTipo(arquivo) : t;
                Uri uri = gravar(act, dados, arquivo, mime);
                act.runOnUiThread(() -> {
                    Toast.makeText(act, "Salvo em Downloads: " + arquivo, Toast.LENGTH_LONG).show();
                    abrir(uri, mime);
                });
                return true;
            } catch (Exception e) {
                act.runOnUiThread(() -> Toast.makeText(act, "Não foi possível salvar o arquivo.", Toast.LENGTH_LONG).show());
                return false;
            }
        }

        /* claras = ícones brancos (tela escura atrás) */
        /* jogos da manutenção: tela cheia de verdade (some barra de status e
           de navegação; deslizar da borda mostra por um instante) */
        void telaCheia(boolean ligar) {
            act.runOnUiThread(() -> {
                WindowInsetsControllerCompat c = WindowCompat.getInsetsController(act.getWindow(), act.getWindow().getDecorView());
                if (ligar) {
                    c.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                    c.hide(androidx.core.view.WindowInsetsCompat.Type.systemBars());
                } else c.show(androidx.core.view.WindowInsetsCompat.Type.systemBars());
            });
        }

        void barras(boolean claras) {
            act.runOnUiThread(() -> {
                act.iconesClaros = claras;
                act.pintarBarras();
            });
        }

        void imprimir(String titulo) {
            act.runOnUiThread(() -> {
                PrintManager pm = (PrintManager) act.getSystemService(Context.PRINT_SERVICE);
                String nome = (titulo == null || titulo.isEmpty()) ? "Sistema B7" : titulo;
                PrintDocumentAdapter ad = web.createPrintDocumentAdapter(nome);
                pm.print(nome, ad, new PrintAttributes.Builder().build());
            });
        }

        /* link de fora do sistema (WhatsApp, Drive, Instagram) → app certo ou navegador */
        boolean abrirFora(String url) {
            Uri u = Uri.parse(url);
            String esquema = u.getScheme() == null ? "" : u.getScheme().toLowerCase();
            if (!esquema.equals("https") && !esquema.equals("http") && !esquema.equals("mailto")
                && !esquema.equals("tel") && !esquema.equals("whatsapp")) return false;
            act.runOnUiThread(() -> {
                try {
                    act.startActivity(new Intent(Intent.ACTION_VIEW, u));
                } catch (Exception e) {
                    Toast.makeText(act, "Nenhum app abre este link.", Toast.LENGTH_SHORT).show();
                }
            });
            return true;
        }

        private void abrir(Uri uri, String mime) {
            try {
                Intent i = new Intent(Intent.ACTION_VIEW);
                i.setDataAndType(uri, mime);
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
                act.startActivity(i);
            } catch (Exception e) {
                /* sem app para esse tipo: o arquivo já está em Downloads */
            }
        }
    }

    static byte[] baixar(String endereco) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(endereco).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(60000);
        c.setInstanceFollowRedirects(true);
        c.setRequestProperty("User-Agent", "SistemaB7App/Android");
        c.setRequestProperty("Accept", "application/vnd.github+json, */*");
        try {
            if (c.getResponseCode() != 200) throw new Exception("HTTP " + c.getResponseCode());
            try (InputStream in = c.getInputStream(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                byte[] b = new byte[64 * 1024];
                int n;
                while ((n = in.read(b)) > 0) out.write(b, 0, n);
                return out.toByteArray();
            }
        } finally {
            c.disconnect();
        }
    }

    /* "text/csv;charset=utf-8" → "text/csv" (o Android recusa o tipo com parâmetros) */
    static String limparTipo(String tipo) {
        if (tipo == null) return "";
        return tipo.split(";")[0].trim().toLowerCase();
    }

    static String nomeSeguro(String nome, String tipo) {
        String n = (nome == null ? "" : nome).replaceAll("[\\\\/:*?\"<>|\\n\\r]", "_").trim();
        if (n.isEmpty()) n = "arquivo";
        if (!n.contains(".") && tipo != null) {
            String ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(tipo);
            if (ext != null) n = n + "." + ext;
        }
        return n;
    }

    static String adivinharTipo(String nome) {
        int p = nome.lastIndexOf('.');
        String t = p < 0 ? null : MimeTypeMap.getSingleton().getMimeTypeFromExtension(nome.substring(p + 1).toLowerCase());
        return t == null ? "application/octet-stream" : t;
    }

    static Uri gravar(Context ctx, byte[] dados, String nome, String mime) throws Exception {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ContentValues v = new ContentValues();
            v.put(MediaStore.Downloads.DISPLAY_NAME, nome);
            v.put(MediaStore.Downloads.MIME_TYPE, mime);
            v.put(MediaStore.Downloads.IS_PENDING, 1);
            Uri uri = ctx.getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
            if (uri == null) throw new Exception("sem acesso a Downloads");
            try (OutputStream os = ctx.getContentResolver().openOutputStream(uri)) {
                os.write(dados);
            }
            v.clear();
            v.put(MediaStore.Downloads.IS_PENDING, 0);
            ctx.getContentResolver().update(uri, v, null, null);
            return uri;
        }
        /* Android 7–9: pasta do próprio app, aberta por FileProvider */
        File dir = ctx.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        if (dir == null) dir = ctx.getFilesDir();
        File f = new File(dir, nome);
        try (FileOutputStream os = new FileOutputStream(f)) {
            os.write(dados);
        }
        return FileProvider.getUriForFile(ctx, ctx.getPackageName() + ".fileprovider", f);
    }
}
