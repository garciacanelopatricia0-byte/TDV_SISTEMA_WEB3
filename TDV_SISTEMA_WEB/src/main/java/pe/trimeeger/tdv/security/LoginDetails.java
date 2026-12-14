package pe.trimeeger.tdv.security;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.security.authentication.AuthenticationDetailsSource;
import pe.trimeeger.tdv.repo.TdvRepository.Lectura;
import pe.trimeeger.tdv.repo.TdvRepository.Metodo;

import java.io.Serializable;

/** Datos del intento de acceso: método elegido en la pantalla, IP y navegador. */
public record LoginDetails(Metodo metodo, Lectura lectura, String ip, String agente) implements Serializable {

    public static Metodo metodoDe(HttpServletRequest req) {
        return "FOTOCHECK".equalsIgnoreCase(req.getParameter("metodo")) ? Metodo.FOTOCHECK : Metodo.PASSWORD;
    }

    /** CAMARA / LECTOR / MANUAL según cómo llegó el código a la pantalla; PASSWORD si no es fotocheck. */
    public static Lectura lecturaDe(HttpServletRequest req) {
        if (metodoDe(req) == Metodo.PASSWORD) return Lectura.PASSWORD;
        String l = req.getParameter("lectura");
        return "CAMARA".equalsIgnoreCase(l) ? Lectura.CAMARA : "LECTOR".equalsIgnoreCase(l) ? Lectura.LECTOR : Lectura.MANUAL;
    }

    public static LoginDetails de(HttpServletRequest req) {
        String ua = req.getHeader("User-Agent");
        return new LoginDetails(metodoDe(req), lecturaDe(req), req.getRemoteAddr(),
                ua == null ? null : ua.substring(0, Math.min(ua.length(), 255)));
    }

    public static class Source implements AuthenticationDetailsSource<HttpServletRequest, LoginDetails> {
        @Override
        public LoginDetails buildDetails(HttpServletRequest req) {
            return LoginDetails.de(req);
        }
    }
}
