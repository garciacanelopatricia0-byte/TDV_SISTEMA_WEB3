package pe.trimeeger.tdv.web;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.EncodeHintType;
import com.google.zxing.client.j2se.MatrixToImageWriter;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.oned.Code128Writer;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.server.ResponseStatusException;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.time.Duration;
import java.util.List;
import java.util.Map;

import static org.springframework.http.HttpStatus.BAD_REQUEST;
import static org.springframework.http.HttpStatus.NOT_FOUND;

/**
 * Fotochecks de DEMOSTRACIÓN (datos simulados del reto). Sirven para probar el lector
 * de código de barras o la cámara del celular durante la sustentación.
 * Se desactiva con tdv.demo.fotochecks=false (obligatorio en producción).
 */
@Controller
public class FotocheckController {

    public record Demo(String codigo, String nombre, String perfil, String area, String usuario) { }

    static final List<Demo> TRABAJADORES = List.of(
            new Demo("TDV-000101", "Carlos Quispe", "OPERARIO", "Tintorería", "cquispe"),
            new Demo("TDV-000102", "María Huamán", "OPERARIO", "Costura", "mhuaman"),
            new Demo("TDV-000103", "Luis Cahua", "OPERARIO", "Tejeduría", "lcahua"),
            new Demo("TDV-000201", "Rosa Tasayco", "SUPERVISOR", "Costura", "rtasayco"),
            new Demo("TDV-000202", "Jorge Pachas", "SUPERVISOR", "Corte", "jpachas"),
            new Demo("TDV-000104", "Pedro Mendoza", "OPERARIO", "Costura", "(sin usuario: solo fotocheck)"));

    static final List<String> PEDIDOS = List.of(
            "PED-2026-0101", "PED-2026-0102", "PED-2026-0104", "PED-2026-0105", "PED-2026-0092");

    private final boolean demo;

    public FotocheckController(@Value("${tdv.demo.fotochecks:false}") boolean demo) {
        this.demo = demo;
    }

    @GetMapping("/demo/fotochecks")
    public String fotochecks(Model model) {
        if (!demo) throw new ResponseStatusException(NOT_FOUND);
        model.addAttribute("trabajadores", TRABAJADORES);
        model.addAttribute("pedidos", PEDIDOS);
        return "fotochecks";
    }

    /** Código de barras Code 128 en PNG. */
    @GetMapping(value = "/fotocheck/{codigo}.png", produces = MediaType.IMAGE_PNG_VALUE)
    public ResponseEntity<byte[]> barras(@PathVariable String codigo) throws IOException {
        if (!demo) throw new ResponseStatusException(NOT_FOUND);
        if (!codigo.matches("^[A-Za-z0-9-]{3,20}$")) throw new ResponseStatusException(BAD_REQUEST);
        try {
            BitMatrix m = new Code128Writer().encode(codigo, BarcodeFormat.CODE_128, 420, 110,
                    Map.of(EncodeHintType.MARGIN, 12));
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            MatrixToImageWriter.writeToStream(m, "PNG", out);
            return ResponseEntity.ok().cacheControl(CacheControl.maxAge(Duration.ofDays(1))).body(out.toByteArray());
        } catch (IllegalArgumentException e) {
            throw new ResponseStatusException(BAD_REQUEST);
        }
    }
}
