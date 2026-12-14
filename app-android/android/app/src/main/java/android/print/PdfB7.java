package android.print;

import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import java.io.File;

/* 5.24.5: PDF vetorial do roteiro — a mesma impressão do WebView (texto de verdade, nítido em
   qualquer zoom) gravada direto num arquivo, sem a caixa de impressão do Android. Fica no pacote
   android.print porque as respostas de layout e de escrita do PrintDocumentAdapter só podem ser
   criadas daqui. Se o aparelho recusar (Error/Exception), quem chama responde "não deu" e o
   sistema cai no PDF de sempre (js/extras.js). */
public class PdfB7 {
    public interface Fim { void pronto(); void falhou(String motivo); }

    public static void gravar(final PrintDocumentAdapter adaptador, PrintAttributes atributos, final File arquivo, final Fim fim) {
        adaptador.onStart();
        adaptador.onLayout(null, atributos, new CancellationSignal(), new PrintDocumentAdapter.LayoutResultCallback() {
            @Override public void onLayoutFinished(PrintDocumentInfo info, boolean mudou) {
                try {
                    final ParcelFileDescriptor saida = ParcelFileDescriptor.open(arquivo,
                        ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_TRUNCATE | ParcelFileDescriptor.MODE_READ_WRITE);
                    adaptador.onWrite(new PageRange[]{PageRange.ALL_PAGES}, saida, new CancellationSignal(), new PrintDocumentAdapter.WriteResultCallback() {
                        @Override public void onWriteFinished(PageRange[] paginas) {
                            try { saida.close(); } catch (Exception e) { }
                            adaptador.onFinish();
                            fim.pronto();
                        }
                        @Override public void onWriteFailed(CharSequence erro) {
                            try { saida.close(); } catch (Exception e) { }
                            adaptador.onFinish();
                            fim.falhou(String.valueOf(erro));
                        }
                    });
                } catch (Throwable t) { fim.falhou(String.valueOf(t)); }
            }
            @Override public void onLayoutFailed(CharSequence erro) { fim.falhou(String.valueOf(erro)); }
        }, new Bundle());
    }
}
